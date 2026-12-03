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
% ---- sel: WHAT goes in (every field optional) ---------------------------------------------------------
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
%
% HOW IT WORKS, in two stages:
%   Stage 1 goes through the sessions one at a time. For each selected area it keeps the selected trials
%   and units, splits the trials by the trial columns in group_by and the units by the unit columns, and
%   stores one small "row" per piece: a unit's mean curve (level 'units'), a trial's population curve
%   (level 'trials'), or the population mean curve (levels 'sessions' and 'subjects').
%   Stage 2 puts the rows of every session together, groups them by all the group_by columns (plus area),
%   and in each group averages the rows into one curve, with the SEM over the chosen kind of sample.

% =====================================================================================================
% 0. Inputs and defaults
% =====================================================================================================
if nargin < 2 || isempty(sel), sel = struct(); end        % no selection given: use everything
if nargin < 3, group_by = {}; end                         % no grouping given: one curve per area
if nargin < 4, opt = struct(); end                        % no options given: all defaults
if ischar(group_by), group_by = {group_by}; end           % allow a single name, e.g. 'state'

% the defaults for every selection field; fill_defaults overwrites the ones the caller gave
s = struct('areas', {{'VISp'}}, 'sessions', [], 'subjects', [], 'genotype', {{}}, 'unit_ids', [], ...
    'units', [], 'state', [], 'params', struct(), 'trials', []);
sel = fill_defaults(s, sel);                              % errors on a misspelt field name
if ischar(sel.areas), sel.areas = {sel.areas}; end        % allow 'VISp' as well as {'VISp'}
if ischar(sel.genotype), sel.genotype = {sel.genotype}; end   % allow 'Sst' as well as {'Sst'}

% the defaults for every option, filled in the same way
o = fill_defaults(struct('signal', 'SingleCell', 'level', 'sessions', 'min_trials', 5, ...
    'resp_window', [], 'pool_areas', false, 'verbose', true), opt);
o.level = validatestring(o.level, {'trials', 'units', 'sessions', 'subjects'});   % also completes 'sess' etc.
o.signal = validatestring(o.signal, {'SingleCell', 'MUA'});

is_mua = strcmp(o.signal, 'MUA');                         % true when the summed-rate signal is used
% MUA is one summed signal per area, so it cannot be split or filtered by unit
if is_mua && (~isempty(sel.unit_ids) || ~isempty(sel.units) || strcmp(o.level, 'units'))
    error(['mean_response: MUA is already summed over all of an area''s units, so unit selections and ' ...
        'level ''units'' do not apply. Use signal ''SingleCell'' (with cell_norm ''none'' for spikes/s).']);
end
meta_keys = {'session_id', 'subject_id', 'genotype', 'area'};   % group_by names that describe a whole session

% =====================================================================================================
% 1. The list of sessions to read
% =====================================================================================================
if ischar(source) || isstring(source)                     % a cache folder
    listing = dir(fullfile(source, 'session_*.mat'));     % every cached session file
    if isempty(listing)
        error('mean_response: no session_*.mat in %s. Run cache_blocks first.', source);
    end
    items = fullfile({listing.folder}, {listing.name});   % full paths, one per session
    ids = cellfun(@(f) sscanf(f, 'session_%d.mat'), {listing.name});   % session id from each file name
    if ~isempty(sel.sessions)
        items = items(ismember(ids, sel.sessions));       % skip unwanted sessions before loading anything
    end
else                                                      % blocks already in memory
    if isstruct(source), source = num2cell(source); end   % a struct array becomes a cell array
    items = source;
end

% =====================================================================================================
% 2. Stage 1: one session at a time, make the rows
% =====================================================================================================
chunks = {};                                              % one table of rows per piece, joined at the end
t = [];                                                   % the time axis, taken from the first session
session_ids = [];                                         % sessions that gave at least one row
src = 0;                                                  % running id of each (session, area, unit group,
                                                          % trial group): used later to count units and trials
for i = 1:numel(items)
    [info, getA] = open_item(items{i});                   % session info, and a function that loads one area

    % --- session-level selection: skip the whole session if it is not wanted
    if ~isempty(sel.sessions) && ~ismember(info.session_id, sel.sessions), continue, end
    if ~isempty(sel.subjects) && ~ismember(info.subject_id, sel.subjects), continue, end
    if ~isempty(sel.genotype) && ~any(cellfun(@(g) contains(info.genotype, g, 'IgnoreCase', true), sel.genotype))
        continue                                          % genotype matches none of the requested strings
    end

    % --- every session must share one time axis, or the curves could not be averaged
    if isempty(t)
        t = info.t;                                       % first session sets it
    elseif numel(info.t) ~= numel(t) || max(abs(info.t - t)) > 1e-9
        error('mean_response: session %d has a different time axis; cache every session with the same opt.', ...
            info.session_id);
    end

    % --- trial selection: one logical per trial, the same for every area of this session
    tr = info.Trials;                                     % one row per trial: onset, parameters, state, speed
    keep_tr = true(height(tr), 1);                        % start with every trial
    if ~isempty(sel.state), keep_tr = keep_tr & ismember(tr.state, sel.state); end   % behavioural state
    for p = fieldnames(sel.params)'                       % each requested stimulus parameter in turn
        if ~ismember(p{1}, tr.Properties.VariableNames)
            error('mean_response: session %d has no trial parameter %s.', info.session_id, p{1});
        end
        keep_tr = keep_tr & ismember(tr.(p{1}), sel.params.(p{1}));   % keep trials with an allowed value
    end
    if ~isempty(sel.trials), keep_tr = keep_tr & logical(sel.trials(tr)); end   % the caller's own rule

    used = false;                                         % becomes true once this session gives a row
    for a = 1:numel(sel.areas)
        A = getA(sel.areas{a});                           % this area: MUA, SingleCell and units
        U = A.units;                                      % one row per unit (a row of S.units)
        % which group_by names are trial columns (tk) and which are unit columns (uk)
        [tk, uk] = split_keys(group_by, tr, U, meta_keys, info.session_id);
        if is_mua && ~isempty(uk)
            error('mean_response: group_by %s is a unit column, which does not apply to MUA.', strjoin(uk, ', '));
        end

        % --- unit selection and unit groups
        if is_mua
            if isempty(U), continue, end                  % no units in this area: its MUA is all NaN, skip
            X = A.MUA;                                    % trials x time, treated as a single "unit"
            ug = 1;                                       % one unit group
            ukeys = table();                              % with no unit columns
            unit_id = NaN;                                % not a real unit
            n_in_ug = height(U);                          % the MUA is the sum over this many units
        else
            keep_u = true(height(U), 1);                  % start with every unit of the area
            if ~isempty(sel.unit_ids), keep_u = keep_u & ismember(U.unit_id, sel.unit_ids); end   % clusters
            if ~isempty(sel.units) && ~isempty(U), keep_u = keep_u & logical(sel.units(U)); end    % own rule
            if ~any(keep_u), continue, end                % nothing left in this area: skip it
            X = A.SingleCell(:, :, keep_u);               % trials x time x selected units
            U = U(keep_u, :);                             % the matching rows of the units table
            unit_id = U.unit_id;                          % their Allen unit ids
            [ug, ukeys] = groups_of(U, uk);               % unit group of each unit, and each group's values
            n_in_ug = accumarray(ug, 1);                  % number of units in each unit group
        end

        % --- trial groups: trials that are selected and have a known value for every group_by column
        ok_tr = keep_tr & all_present(tr, tk);            % NaN values (e.g. a few dot trials) are dropped
        [tg_sub, tkeys] = groups_of(tr(ok_tr, :), tk);    % group of each kept trial, and each group's values
        tg = nan(height(tr), 1);                          % group number for every trial, NaN = not used
        tg(ok_tr) = tg_sub;

        % --- one or more rows per (trial group, unit group)
        for k = 1:height(tkeys)
            idx = find(tg == k);                          % the trials in this group
            if numel(idx) < o.min_trials, continue, end   % too few trials: this session gives nothing here
            for g = 1:max(ug)
                src = src + 1;                            % a new (session, area, unit group, trial group)
                Xg = X(idx, :, ug == g);                  % trials x time x units of this piece
                switch o.level
                    case 'trials'
                        C = mean(Xg, 3, 'omitnan');                     % population curve of each trial
                        uid = nan(size(C, 1), 1);                       % rows are not single units
                    case 'units'
                        C = permute(mean(Xg, 1, 'omitnan'), [3 2 1]);   % each unit's trial-averaged curve
                        uid = unit_id(ug == g);                         % which unit each row is
                    otherwise
                        C = mean(mean(Xg, 1, 'omitnan'), 3, 'omitnan'); % average over trials, then units
                        uid = NaN;                                      % one population row
                end
                n = size(C, 1);                           % number of rows this piece adds
                % the session description, repeated on every row
                chunk = table(repmat(info.session_id, n, 1), repmat(info.subject_id, n, 1), ...
                    repmat({info.genotype}, n, 1), repmat(sel.areas(a), n, 1), uid, ...
                    'VariableNames', {'session_id', 'subject_id', 'genotype', 'area', 'unit_id_'});
                % the trial group's values (e.g. Speed_deg_s 64, state 2), one column each
                for c = 1:width(tkeys), chunk.(tkeys.Properties.VariableNames{c}) = repmat(tkeys{k, c}, n, 1); end
                % the unit group's values (e.g. is_rs true), one column each
                for c = 1:width(ukeys), chunk.(ukeys.Properties.VariableNames{c}) = repmat(ukeys{g, c}, n, 1); end
                chunk.src = repmat(src, n, 1);            % which piece the rows came from
                chunk.n_trials = repmat(numel(idx), n, 1);   % trials behind the piece
                chunk.n_units = repmat(n_in_ug(g), n, 1); % units behind the piece
                chunk.curve = double(C);                  % the curves themselves, n x time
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
rows = vertcat(chunks{:});                                % every row of every session in one table

% =====================================================================================================
% 3. Stage 2: one curve per combination of the group_by values
% =====================================================================================================
gcols = group_by;                                         % the columns that define a curve
if ~o.pool_areas && ~ismember('area', gcols), gcols = [{'area'}, gcols]; end   % areas apart, unless pooled
[G, curves] = groups_of(rows, gcols);                     % curve number of each row, and each curve's values

nG = height(curves);                                      % number of curves
T = numel(t);                                             % number of time bins
curves.curve = nan(nG, T);                                % the mean curve
curves.sem = nan(nG, T);                                  % its standard error
[curves.n, curves.n_sessions, curves.n_subjects, curves.n_units, curves.n_trials] = deal(zeros(nG, 1));
if ~isempty(o.resp_window)
    in_resp = t >= o.resp_window(1) & t < o.resp_window(2);   % bins inside the response window
    [curves.resp, curves.resp_sem] = deal(nan(nG, 1));
end
samples = cell(nG, 1);                                    % the sample curves behind each mean
sample_info = cell(nG, 1);                                % which session / subject / unit each sample is

for g = 1:nG
    rg = rows(G == g, :);                                 % the rows that make up this curve
    switch o.level
        case {'trials', 'units'}
            Y = rg.curve;                                 % every row is already one sample
            info_g = rg(:, {'session_id', 'subject_id', 'area', 'unit_id_'});
            info_g.Properties.VariableNames{'unit_id_'} = 'unit_id';
        case {'sessions', 'subjects'}
            % a session can have several rows here (pooled areas, or a unit column not in group_by):
            % its curve is their mean weighted by unit count, i.e. the mean over all its units
            [sg, sid, subj] = findgroups(rg.session_id, rg.subject_id);   % session of each row
            Y = nan(numel(sid), T);                       % one curve per session
            for j = 1:numel(sid)
                c = rg.curve(sg == j, :);                 % this session's rows
                w = rg.n_units(sg == j) .* ~isnan(c);     % weight = units, 0 where the curve is NaN
                c(isnan(c)) = 0;                          % NaN would spoil the sum; its weight is 0 anyway
                Y(j, :) = sum(c .* w, 1) ./ sum(w, 1);    % weighted mean over the rows
            end
            info_g = table(sid, subj, 'VariableNames', {'session_id', 'subject_id'});
            if strcmp(o.level, 'subjects')                % then average the sessions of each animal
                [bg, subj2] = findgroups(info_g.subject_id);
                Ys = nan(numel(subj2), T);
                n_ses = zeros(numel(subj2), 1);
                for j = 1:numel(subj2)
                    Ys(j, :) = mean(Y(bg == j, :), 1, 'omitnan');   % mean of this animal's sessions
                    n_ses(j) = sum(bg == j);                        % how many sessions it had
                end
                Y = Ys;                                   % now one curve per animal
                info_g = table(subj2, n_ses, 'VariableNames', {'subject_id', 'n_sessions'});
            end
    end
    samples{g} = Y;                                       % keep the samples, e.g. for model fitting
    sample_info{g} = info_g;
    n_bin = sum(~isnan(Y), 1);                            % samples with a value in each bin
    curves.curve(g, :) = mean(Y, 1, 'omitnan');           % the mean over samples
    curves.sem(g, :) = std(Y, 0, 1, 'omitnan') ./ sqrt(n_bin);   % SEM over samples
    curves.n(g) = size(Y, 1);                             % number of samples
    curves.n_sessions(g) = numel(unique(rg.session_id));
    curves.n_subjects(g) = numel(unique(rg.subject_id));
    [~, first] = unique(rg.src);                          % one row per piece, so nothing is counted twice
    curves.n_trials(g) = sum(rg.n_trials(first));         % trials, summed over sessions
    if strcmp(o.level, 'units')
        curves.n_units(g) = height(rg);                   % every row is one unit
    else
        curves.n_units(g) = sum(rg.n_units(first));       % units, summed over sessions
    end
    if ~isempty(o.resp_window)
        r = mean(Y(:, in_resp), 2, 'omitnan');            % one number per sample: mean over the window
        curves.resp(g) = mean(r, 'omitnan');              % its mean over samples
        curves.resp_sem(g) = std(r, 'omitnan') / sqrt(sum(~isnan(r)));   % and SEM
    end
end
if o.verbose
    fprintf('mean_response: %d curves from %d sessions, mean +- SEM over %s\n', nG, numel(session_ids), o.level);
end

% everything returned in one struct
R = struct('t', t, 'curves', curves, 'samples', {samples}, 'sample_info', {sample_info}, 'rows', rows, ...
    'sel', sel, 'group_by', {group_by}, 'opt', o, 'session_ids', session_ids);
end

% =====================================================================================================
% Small helper functions
% =====================================================================================================
function o = fill_defaults(o, given)
% copy each field of given over the defaults in o; a field o does not have is a typo, so stop
for f = fieldnames(given)'
    if ~isfield(o, f{1})
        error('mean_response: unknown field ''%s''.', f{1});
    end
    o.(f{1}) = given.(f{1});
end
end

function [info, getA] = open_item(item)
% session info (everything but the areas) and a function returning one area, from a file or a block
if ischar(item) || isstring(item)                         % a cache file: load info now, areas when asked
    L = load(item, 'info');
    info = L.info;
    getA = @(area) load_area(item, area);
else                                                      % a block from trial_block, already in memory
    info = rmfield(item, 'Area');
    if ~isfield(info, 'subject_id'), info.subject_id = info.session_id; end   % not in a bare block
    if ~isfield(info, 'genotype'), info.genotype = ''; end
    getA = @(area) area_of(item, area);
end
if ischar(info.subject_id) || isstring(info.subject_id)   % stored as text, e.g. '760960650'
    info.subject_id = str2double(info.subject_id);        % make it a number, like session_id
end
info.genotype = char(info.genotype);                      % always char, so contains() works
end

function A = load_area(file, area)
% load only the variable A_<area> from a cache file
v = ['A_' area];
w = whos('-file', file);                                  % the variables in the file, without loading them
if ~ismember(v, {w.name})
    error('mean_response: %s has no %s. Add it to the areas in cache_blocks and run it again.', file, area);
end
L = load(file, v);
A = L.(v);
end

function A = area_of(B, area)
% one area of a block in memory
if ~isfield(B.Area, area)
    error('mean_response: block of session %d has no area %s.', B.session_id, area);
end
A = B.Area.(area);
end

function [tk, uk] = split_keys(group_by, tr, U, meta_keys, session_id)
% sort the group_by names into trial columns (tk) and unit columns (uk); session fields are neither,
% because every row already carries them
tk = {};
uk = {};
for k = 1:numel(group_by)
    name = group_by{k};
    if ismember(name, meta_keys)
        continue                                          % session_id, subject_id, genotype, area
    elseif ismember(name, tr.Properties.VariableNames)
        tk{end + 1} = name; %#ok<AGROW>                   % e.g. Speed_deg_s, state
    elseif ismember(name, U.Properties.VariableNames)
        uk{end + 1} = name; %#ok<AGROW>                   % e.g. is_rs, unit_id
    else
        error('mean_response: ''%s'' is not a trial column, a units column or a session field in session %d.', ...
            name, session_id);
    end
end
if ismember('unit_id', uk), uk = setdiff(uk, {'unit_id'}, 'stable'); uk = [uk, {'unit_id'}]; end   % unit_id last
end

function ok = all_present(tr, keys)
% true for trials whose value in every key column is known (not NaN)
ok = true(height(tr), 1);
for k = 1:numel(keys)
    v = tr.(keys{k});
    if isnumeric(v), ok = ok & ~isnan(v); end             % text columns cannot be NaN
end
end

function [g, keys] = groups_of(T, names)
% group number of each row of T over the columns names, and one row of key values per group.
% With no names, every row is in group 1 (and keys is a table with one row and no columns).
if isempty(names) || height(T) == 0
    g = ones(height(T), 1);
    keys = table('Size', [double(height(T) > 0), 0], 'VariableTypes', {}, 'VariableNames', {});
    return
end
[g, keys] = findgroups(T(:, names));                      % MATLAB's grouping: one number per combination
end
