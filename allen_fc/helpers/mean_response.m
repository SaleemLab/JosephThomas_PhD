function R = mean_response(source, sel, group_by, opt)
%MEAN_RESPONSE  Mean response curves for any selection of animals, areas, units and trials, split any way.
%
%   R = mean_response(cache_folder, sel, group_by, opt)
%   R = mean_response({B1, B2, ...}, sel, group_by, opt)        blocks from trial_block.m, already in memory
%
%   Example: V1 of every animal, one curve per dot speed and behavioural state, mean +- SEM over sessions
%     sel = struct('areas', {{'VISp'}});
%     R = mean_response(fullfile(cache_dir, 'dot_motion'), sel, {'Speed_deg_s', 'state'});
%     plot_mean_response(R, 'state', 'Speed_deg_s');
%
% ---- source -----------------------------------------------------------------------------------------
%   A folder made by cache_blocks.m (cache_dir/<stim_name>), read one session at a time, or a cell array of
%   blocks B returned by trial_block.m.
%
% ---- sel: WHAT goes in (every field optional except areas) --------------------------------------------
%   areas      {'VISp'}     cell array of areas. Each area gets its own curves unless opt.pool_areas
%   sessions   []           session ids to use; [] = all
%   subjects   []           subject (animal) ids to use; [] = all
%   genotype   {}           keep sessions whose genotype contains any of these strings, e.g. {'Sst', 'Pvalb'}
%   unit_ids   []           particular units (clusters): S.units.unit_id, unique across the dataset
%   units      []           function of the units table returning a logical, e.g. @(u) u.is_rs & u.snr > 2
%   state      []           1 = running, 2 = stationary, 0 = neither; e.g. [1 2] drops 'neither'. [] = all
%   params     struct()     trial parameter -> allowed values, e.g. struct('Speed_deg_s', [64 128], 'Dir', 0)
%   trials     []           function of the trials table returning a logical, e.g. @(tr) tr.mean_speed_cm_s > 10
%
% ---- group_by: HOW it is split (one curve per combination) --------------------------------------------
%   A cell array of names. Each name can be
%     a trial column     e.g. 'Speed_deg_s', 'Dir', 'orientation', 'contrast', 'state', 'condition', 'block'
%     a units column     e.g. 'is_rs', 'probe', 'unit_id' (one curve per cluster)
%     a session field    'session_id', 'subject_id', 'genotype', 'area'
%   {} = one curve (per area) from everything selected.
%
% ---- opt ----------------------------------------------------------------------------------------------
%   signal       ['SingleCell'] 'SingleCell': units as normalised by trial_block (opt.cell_norm), averaged
%                               so every unit counts equally. 'MUA': the area's summed rate (spikes/s); unit
%                               selections and unit columns in group_by do not apply to it
%   level        ['sessions']   what one sample is, i.e. what the mean and SEM are taken over:
%                                 'trials'   every trial of every session pooled (population mean per trial)
%                                 'units'    every unit's trial-averaged curve
%                                 'sessions' each session's population curve (the mean of its units)
%                                 'subjects' each animal's curve (the mean of its sessions)
%   min_trials   [5]            a session contributes to a curve only with at least this many trials in it
%   resp_window  []             e.g. [0 1]: also return a scalar response per curve, the mean over these
%                               times (s from onset), with its SEM over samples. Handy for tuning curves
%   pool_areas   [false]        true = put all selected areas' units together instead of one curve per area
%   verbose      [true]
%
% ---- R ------------------------------------------------------------------------------------------------
%   R.t             1 x T bin centres (s from onset)
%   R.curves        table, one row per curve: the group_by values (and area), then
%                     curve (1 x T mean), sem (1 x T), n (samples), n_sessions, n_subjects, n_units,
%                     n_trials, and resp / resp_sem if resp_window was given
%   R.samples       cell, one per row of R.curves: n x T, the sample curves behind each mean
%                   (e.g. one row per session). Fit models to these, or to R.curves.curve
%   R.sample_info   cell, one per row of R.curves: a table saying which session / subject / unit each sample is
%   R.rows          the unit-group-level curves everything is built from
%   R.sel, R.group_by, R.opt, R.session_ids (sessions that contributed)

if nargin < 2 || isempty(sel), sel = struct(); end
if nargin < 3, group_by = {}; end
if nargin < 4, opt = struct(); end
if ischar(group_by), group_by = {group_by}; end

s = struct('areas', {{'VISp'}}, 'sessions', [], 'subjects', [], 'genotype', {{}}, 'unit_ids', [], ...
    'units', [], 'state', [], 'params', struct(), 'trials', []);
sel = fill_defaults(s, sel);
if ischar(sel.areas), sel.areas = {sel.areas}; end
if ischar(sel.genotype), sel.genotype = {sel.genotype}; end
o = fill_defaults(struct('signal', 'SingleCell', 'level', 'sessions', 'min_trials', 5, ...
    'resp_window', [], 'pool_areas', false, 'verbose', true), opt);
o.level = validatestring(o.level, {'trials', 'units', 'sessions', 'subjects'});
o.signal = validatestring(o.signal, {'SingleCell', 'MUA'});

is_mua = strcmp(o.signal, 'MUA');
if is_mua && (~isempty(sel.unit_ids) || ~isempty(sel.units) || strcmp(o.level, 'units'))
    error(['mean_response: MUA is already summed over all of an area''s units, so unit selections and ' ...
        'level ''units'' do not apply. Use signal ''SingleCell'' (with cell_norm ''none'' for spikes/s).']);
end
meta_keys = {'session_id', 'subject_id', 'genotype', 'area'};

% ---- the sessions to read ------------------------------------------------------------------------------
if ischar(source) || isstring(source)
    listing = dir(fullfile(source, 'session_*.mat'));
    if isempty(listing)
        error('mean_response: no session_*.mat in %s. Run cache_blocks first.', source);
    end
    items = fullfile({listing.folder}, {listing.name});
    ids = cellfun(@(f) sscanf(f, 'session_%d.mat'), {listing.name});
    if ~isempty(sel.sessions)
        items = items(ismember(ids, sel.sessions));
    end
else
    if isstruct(source), source = num2cell(source); end
    items = source;
end

chunks = {};
t = [];
session_ids = [];
src = 0;                                         % running id of each (session, area, unit group, trial group)
for i = 1:numel(items)
    [info, getA] = open_item(items{i});
    if ~isempty(sel.sessions) && ~ismember(info.session_id, sel.sessions), continue, end
    if ~isempty(sel.subjects) && ~ismember(info.subject_id, sel.subjects), continue, end
    if ~isempty(sel.genotype) && ~any(cellfun(@(g) contains(info.genotype, g, 'IgnoreCase', true), sel.genotype))
        continue
    end
    if isempty(t)
        t = info.t;
    elseif numel(info.t) ~= numel(t) || max(abs(info.t - t)) > 1e-9
        error('mean_response: session %d has a different time axis; cache every session with the same opt.', ...
            info.session_id);
    end

    % trials: the same for every area of this session
    tr = info.Trials;
    keep_tr = true(height(tr), 1);
    if ~isempty(sel.state), keep_tr = keep_tr & ismember(tr.state, sel.state); end
    for p = fieldnames(sel.params)'
        if ~ismember(p{1}, tr.Properties.VariableNames)
            error('mean_response: session %d has no trial parameter %s.', info.session_id, p{1});
        end
        keep_tr = keep_tr & ismember(tr.(p{1}), sel.params.(p{1}));
    end
    if ~isempty(sel.trials), keep_tr = keep_tr & logical(sel.trials(tr)); end

    used = false;
    for a = 1:numel(sel.areas)
        A = getA(sel.areas{a});
        U = A.units;
        [tk, uk] = split_keys(group_by, tr, U, meta_keys, info.session_id);
        if is_mua && ~isempty(uk)
            error('mean_response: group_by %s is a unit column, which does not apply to MUA.', strjoin(uk, ', '));
        end

        % units
        if is_mua
            if isempty(U), continue, end         % no units in this area: MUA is all NaN
            X = A.MUA;                           % M x T, one "unit"
            ug = 1; ukeys = table(); unit_id = NaN; n_in_ug = height(U);
        else
            keep_u = true(height(U), 1);
            if ~isempty(sel.unit_ids), keep_u = keep_u & ismember(U.unit_id, sel.unit_ids); end
            if ~isempty(sel.units) && ~isempty(U), keep_u = keep_u & logical(sel.units(U)); end
            if ~any(keep_u), continue, end
            X = A.SingleCell(:, :, keep_u);
            U = U(keep_u, :);
            unit_id = U.unit_id;
            [ug, ukeys] = groups_of(U, uk);
            n_in_ug = accumarray(ug, 1);
        end

        % trial groups
        ok_tr = keep_tr & all_present(tr, tk);
        [tg_sub, tkeys] = groups_of(tr(ok_tr, :), tk);
        tg = nan(height(tr), 1);
        tg(ok_tr) = tg_sub;

        for k = 1:height(tkeys)
            idx = find(tg == k);
            if numel(idx) < o.min_trials, continue, end
            for g = 1:max(ug)
                src = src + 1;
                Xg = X(idx, :, ug == g);         % trials x T x units of this group
                switch o.level
                    case 'trials'
                        C = mean(Xg, 3, 'omitnan');                     % one curve per trial
                        uid = nan(size(C, 1), 1);
                    case 'units'
                        C = permute(mean(Xg, 1, 'omitnan'), [3 2 1]);   % one curve per unit
                        uid = unit_id(ug == g);
                    otherwise
                        C = mean(mean(Xg, 1, 'omitnan'), 3, 'omitnan'); % one curve: the population
                        uid = NaN;
                end
                n = size(C, 1);
                chunk = table(repmat(info.session_id, n, 1), repmat(info.subject_id, n, 1), ...
                    repmat({info.genotype}, n, 1), repmat(sel.areas(a), n, 1), uid, ...
                    'VariableNames', {'session_id', 'subject_id', 'genotype', 'area', 'unit_id_'});
                for c = 1:width(tkeys), chunk.(tkeys.Properties.VariableNames{c}) = repmat(tkeys{k, c}, n, 1); end
                for c = 1:width(ukeys), chunk.(ukeys.Properties.VariableNames{c}) = repmat(ukeys{g, c}, n, 1); end
                chunk.src = repmat(src, n, 1);
                chunk.n_trials = repmat(numel(idx), n, 1);
                chunk.n_units = repmat(n_in_ug(g), n, 1);
                chunk.curve = double(C);
                chunks{end + 1} = chunk; %#ok<AGROW>
                used = true;
            end
        end
    end
    if used
        session_ids(end + 1) = info.session_id; %#ok<AGROW>
        if o.verbose, fprintf('mean_response: session %d used\n', info.session_id); end
    end
end
if isempty(chunks)
    error('mean_response: nothing matched the selection (check areas, sessions, params and min_trials).');
end
rows = vertcat(chunks{:});

% ---- one curve per combination of the group_by values ------------------------------------------------
gcols = group_by;
if ~o.pool_areas && ~ismember('area', gcols), gcols = [{'area'}, gcols]; end
[G, curves] = groups_of(rows, gcols);

nG = height(curves);
T = numel(t);
curves.curve = nan(nG, T);
curves.sem = nan(nG, T);
[curves.n, curves.n_sessions, curves.n_subjects, curves.n_units, curves.n_trials] = deal(zeros(nG, 1));
if ~isempty(o.resp_window)
    in_resp = t >= o.resp_window(1) & t < o.resp_window(2);
    [curves.resp, curves.resp_sem] = deal(nan(nG, 1));
end
samples = cell(nG, 1);
sample_info = cell(nG, 1);

for g = 1:nG
    rg = rows(G == g, :);
    switch o.level
        case {'trials', 'units'}
            Y = rg.curve;
            info_g = rg(:, {'session_id', 'subject_id', 'area', 'unit_id_'});
            info_g.Properties.VariableNames{'unit_id_'} = 'unit_id';
        case {'sessions', 'subjects'}
            % session curve = the mean of its unit-group curves weighted by unit count (with pool_areas or a
            % unit column outside group_by, a session can have several rows here)
            [sg, sid, subj] = findgroups(rg.session_id, rg.subject_id);
            Y = nan(numel(sid), T);
            for j = 1:numel(sid)
                c = rg.curve(sg == j, :);
                w = rg.n_units(sg == j) .* ~isnan(c);
                c(isnan(c)) = 0;
                Y(j, :) = sum(c .* w, 1) ./ sum(w, 1);
            end
            info_g = table(sid, subj, 'VariableNames', {'session_id', 'subject_id'});
            if strcmp(o.level, 'subjects')
                [bg, subj2] = findgroups(info_g.subject_id);
                Ys = nan(numel(subj2), T);
                n_ses = zeros(numel(subj2), 1);
                for j = 1:numel(subj2)
                    Ys(j, :) = mean(Y(bg == j, :), 1, 'omitnan');
                    n_ses(j) = sum(bg == j);
                end
                Y = Ys;
                info_g = table(subj2, n_ses, 'VariableNames', {'subject_id', 'n_sessions'});
            end
    end
    samples{g} = Y;
    sample_info{g} = info_g;
    n_bin = sum(~isnan(Y), 1);
    curves.curve(g, :) = mean(Y, 1, 'omitnan');
    curves.sem(g, :) = std(Y, 0, 1, 'omitnan') ./ sqrt(n_bin);
    curves.n(g) = size(Y, 1);
    curves.n_sessions(g) = numel(unique(rg.session_id));
    curves.n_subjects(g) = numel(unique(rg.subject_id));
    [~, first] = unique(rg.src);
    curves.n_trials(g) = sum(rg.n_trials(first));
    if strcmp(o.level, 'units')
        curves.n_units(g) = height(rg);
    else
        curves.n_units(g) = sum(rg.n_units(first));
    end
    if ~isempty(o.resp_window)
        r = mean(Y(:, in_resp), 2, 'omitnan');
        curves.resp(g) = mean(r, 'omitnan');
        curves.resp_sem(g) = std(r, 'omitnan') / sqrt(sum(~isnan(r)));
    end
end
if o.verbose
    fprintf('mean_response: %d curves from %d sessions, mean +- SEM over %s\n', nG, numel(session_ids), o.level);
end

R = struct('t', t, 'curves', curves, 'samples', {samples}, 'sample_info', {sample_info}, 'rows', rows, ...
    'sel', sel, 'group_by', {group_by}, 'opt', o, 'session_ids', session_ids);
end

% ===================================================================================================
function o = fill_defaults(o, given)
for f = fieldnames(given)'
    if ~isfield(o, f{1})
        error('mean_response: unknown field ''%s''.', f{1});
    end
    o.(f{1}) = given.(f{1});
end
end

function [info, getA] = open_item(item)
% info (everything but the areas) and a function returning one area, from a cache file or a block in memory
if ischar(item) || isstring(item)
    L = load(item, 'info');
    info = L.info;
    getA = @(area) load_area(item, area);
else
    info = rmfield(item, 'Area');
    if ~isfield(info, 'subject_id'), info.subject_id = info.session_id; end
    if ~isfield(info, 'genotype'), info.genotype = ''; end
    getA = @(area) area_of(item, area);
end
if ischar(info.subject_id) || isstring(info.subject_id)   % stored as text, e.g. '760960650'
    info.subject_id = str2double(info.subject_id);
end
info.genotype = char(info.genotype);
end

function A = load_area(file, area)
v = ['A_' area];
w = whos('-file', file);
if ~ismember(v, {w.name})
    error('mean_response: %s has no %s. Add it to the areas in cache_blocks and run it again.', file, area);
end
L = load(file, v);
A = L.(v);
end

function A = area_of(B, area)
if ~isfield(B.Area, area)
    error('mean_response: block of session %d has no area %s.', B.session_id, area);
end
A = B.Area.(area);
end

function [tk, uk] = split_keys(group_by, tr, U, meta_keys, session_id)
% which group_by names are trial columns and which are unit columns (session fields are neither)
tk = {};
uk = {};
for k = 1:numel(group_by)
    name = group_by{k};
    if ismember(name, meta_keys)
        continue
    elseif ismember(name, tr.Properties.VariableNames)
        tk{end + 1} = name; %#ok<AGROW>
    elseif ismember(name, U.Properties.VariableNames)
        uk{end + 1} = name; %#ok<AGROW>
    else
        error('mean_response: ''%s'' is not a trial column, a units column or a session field in session %d.', ...
            name, session_id);
    end
end
if ismember('unit_id', uk), uk = setdiff(uk, {'unit_id'}, 'stable'); uk = [uk, {'unit_id'}]; end
end

function ok = all_present(tr, keys)
% trials whose group_by values are all known (not NaN)
ok = true(height(tr), 1);
for k = 1:numel(keys)
    v = tr.(keys{k});
    if isnumeric(v), ok = ok & ~isnan(v); end
end
end

function [g, keys] = groups_of(T, names)
% group number of each row of T over the columns names, and one row of key values per group
if isempty(names) || height(T) == 0
    g = ones(height(T), 1);
    keys = table('Size', [double(height(T) > 0), 0], 'VariableTypes', {}, 'VariableNames', {});
    return
end
[g, keys] = findgroups(T(:, names));
end
