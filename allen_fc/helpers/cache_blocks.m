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
%
%   Each cache file holds:
%     info        everything trial_block returns except Area, plus subject_id, genotype, sex, age_in_days
%     A_<area>    B.Area.<area> for each area (MUA, SingleCell, units)
%   Areas are saved as separate variables, so mean_response.m can load only the ones it needs.
%
%   A session that is already cached with the same opt is skipped. If opt changed, or an area is missing
%   from the file, the session is rebuilt. Sessions without the stimulus are skipped with a message.

if nargin < 5 || isempty(opt)
    opt = struct();
end
if nargin < 6
    sessions = [];
end
if ischar(areas)
    areas = {areas};
end
out_dir = fullfile(cache_dir, stim_name);
if ~exist(out_dir, 'dir')
    mkdir(out_dir);
end

listing = dir(fullfile(data_dir, 'session_*.mat'));
listing = listing(~cellfun(@isempty, regexp({listing.name}, '^session_\d+\.mat$')));
ids = cellfun(@(s) sscanf(s, 'session_%d.mat'), {listing.name});
if ~isempty(sessions)
    keep = ismember(ids, sessions);
    listing = listing(keep);
    ids = ids(keep);
end

files = {};
for i = 1:numel(listing)
    out_file = fullfile(out_dir, sprintf('session_%d.mat', ids(i)));
    if exist(out_file, 'file') && is_current(out_file, areas, opt)
        fprintf('%d: already cached\n', ids(i));
        files{end + 1} = out_file; %#ok<AGROW>
        continue
    end

    tic;
    S = load(fullfile(listing(i).folder, listing(i).name), 'units', 'spike_times', 'stim', 'running', 'meta', 'invalid');
    if ~isfield(S.stim, stim_name)
        fprintf('%d: no %s, skipped\n', ids(i), stim_name);
        continue
    end
    B = trial_block(S, stim_name, areas, opt);

    info = rmfield(B, 'Area');
    info.subject_id = S.meta.subject_id;
    info.genotype = S.meta.genotype;
    info.sex = S.meta.sex;
    info.age_in_days = S.meta.age_in_days;
    info.areas = areas;
    info.opt_requested = opt;                % what was asked for, used to tell if the cache is current
    clear S

    vars = struct('info', info);
    n_units = zeros(1, numel(areas));
    for a = 1:numel(areas)
        vars.(['A_' areas{a}]) = B.Area.(areas{a});
        n_units(a) = height(B.Area.(areas{a}).units);
    end
    save(out_file, '-struct', 'vars', '-v7.3');
    files{end + 1} = out_file; %#ok<AGROW>
    fprintf('%d: cached in %.0f s, units per area %s\n', ids(i), toc, mat2str(n_units));
end
end

function ok = is_current(file, areas, opt)
% true if the file was made with the same options and holds every requested area
ok = false;
try
    w = whos('-file', file);
    names = {w.name};
    if ~all(ismember(strcat('A_', areas), names))
        return
    end
    L = load(file, 'info');
    ok = isequal(L.info.opt_requested, opt);
catch
end
end
