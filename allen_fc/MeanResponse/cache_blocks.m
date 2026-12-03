function files = cache_blocks(data_dir, cache_dir, stim_name, areas, opt, sessions)
%CACHE_BLOCKS  Run trial_block on every session once and save the result locally, one file per session.
%
%   cache_blocks(data_dir, cache_dir, 'dot_motion', {'VISp', 'LGd'}, opt)
%   cache_blocks(data_dir, cache_dir, 'dot_motion', {'VISp'}, opt, [779839471 781842082])
%
%   data_dir   folder with the session_<id>.mat files (read only: nothing is written there)
%   cache_dir  a LOCAL folder for the results. Files go in cache_dir/<stim_name>/session_<id>.mat
%   areas      cell array of area names, e.g. {'VISp', 'VISl', 'LGd'}
%   opt        options for trial_block.m (window, bin_s, smoothing, cell_norm, ...)
%   sessions   optional list of session ids; [] or missing = every session in data_dir
%   files      the cache files that exist for this call, one per session
%
%   Each cache file holds:
%     info        everything trial_block returns except Area, plus subject_id, genotype, sex, age_in_days
%     A_<area>    B.Area.<area> for each area (MUA, SingleCell, units)
%   Areas are saved as separate variables, so mean_response.m can load only the ones it needs.
%
%   A session that is already cached with the same opt is skipped. If opt changed, or an area is missing
%   from the file, the session is rebuilt (with only the areas asked for this time). Sessions without the
%   stimulus are skipped with a message.

% ---- inputs ---------------------------------------------------------------------------------------
if nargin < 5 || isempty(opt)
    opt = struct();                              % no options: trial_block's defaults
end
if nargin < 6
    sessions = [];                               % no session list: every session
end
if ischar(areas)
    areas = {areas};                             % allow 'VISp' as well as {'VISp'}
end
out_dir = fullfile(cache_dir, stim_name);        % one sub-folder per stimulus
if ~exist(out_dir, 'dir')
    mkdir(out_dir);                              % make it the first time
end

% ---- the session files on the server ---------------------------------------------------------------
listing = dir(fullfile(data_dir, 'session_*.mat'));
listing = listing(~cellfun(@isempty, regexp({listing.name}, '^session_\d+\.mat$')));   % only session_<id>.mat
ids = cellfun(@(s) sscanf(s, 'session_%d.mat'), {listing.name});   % the id in each file name
if ~isempty(sessions)
    keep = ismember(ids, sessions);              % only the sessions asked for
    listing = listing(keep);
    ids = ids(keep);
end

% ---- one session at a time --------------------------------------------------------------------------
files = {};
for i = 1:numel(listing)
    out_file = fullfile(out_dir, sprintf('session_%d.mat', ids(i)));   % where this session's cache goes
    if exist(out_file, 'file') && is_current(out_file, areas, opt)
        fprintf('%d: already cached\n', ids(i));    % same options and all areas present: nothing to do
        files{end + 1} = out_file; %#ok<AGROW>
        continue
    end

    t0 = tic;                                    % time this session
    % load only what trial_block needs (not the waveforms, eye tracking, opto, ...)
    S = load(fullfile(listing(i).folder, listing(i).name), 'units', 'spike_times', 'stim', 'running', 'meta', 'invalid');
    if ~isfield(S.stim, stim_name)
        fprintf('%d: no %s, skipped\n', ids(i), stim_name);   % e.g. the two nonstandard dot-motion sessions
        continue
    end
    B = trial_block(S, stim_name, areas, opt);   % bin, smooth, normalise: the agreed format

    info = rmfield(B, 'Area');                   % everything except the (large) per-area data
    info.subject_id = S.meta.subject_id;         % which animal
    info.genotype = S.meta.genotype;             % e.g. 'Sst-IRES-Cre/wt;Ai32(RCL-ChR2(H134R)_EYFP)/wt'
    info.sex = S.meta.sex;
    info.age_in_days = S.meta.age_in_days;
    info.areas = areas;                          % the areas saved in this file
    info.opt_requested = opt;                    % what was asked for, used to tell if the cache is current
    clear S                                      % free the ~1 GB session before saving

    vars = struct('info', info);                 % the variables to save, as fields of one struct
    n_units = zeros(1, numel(areas));
    for a = 1:numel(areas)
        vars.(['A_' areas{a}]) = B.Area.(areas{a});   % one variable per area, e.g. A_VISp
        n_units(a) = height(B.Area.(areas{a}).units); % for the progress message
    end
    save(out_file, '-struct', 'vars', '-v7.3');  % each field becomes its own variable in the file
    files{end + 1} = out_file; %#ok<AGROW>
    fprintf('%d: cached in %.0f s, units per area %s\n', ids(i), toc(t0), mat2str(n_units));
end
end

function ok = is_current(file, areas, opt)
% true if the file was made with the same options and holds every requested area
ok = false;
try
    w = whos('-file', file);                     % list the variables without loading them
    names = {w.name};
    if ~all(ismember(strcat('A_', areas), names))
        return                                   % an area is missing: rebuild
    end
    L = load(file, 'info');
    ok = isequal(L.info.opt_requested, opt);     % same options (field order does not matter)
catch
    % an unreadable or half-written file counts as not current, so it is rebuilt
end
end
