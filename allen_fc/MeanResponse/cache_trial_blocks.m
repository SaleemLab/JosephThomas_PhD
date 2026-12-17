function cache_files = cache_trial_blocks(data_dir, cache_dir, stimulus_name, areas, block_options, sessions)
%CACHE_TRIAL_BLOCKS  Run trial_block on every session once and save the result locally, one file per session.
%
%   cache_trial_blocks(data_dir, cache_dir, 'dot_motion', {'VISp', 'LGd'}, block_options)
%   cache_trial_blocks(data_dir, cache_dir, 'dot_motion', {'VISp'}, block_options, [779839471 781842082])
%
%   data_dir        folder with the raw session_<id>.mat files (only read: nothing is written there)
%   cache_dir       a LOCAL folder for the results. Files go in cache_dir/<stimulus_name>/session_<id>.mat
%   stimulus_name   the stimulus to cut into trials, e.g. 'dot_motion' or 'drifting_gratings_75_repeats'
%   areas           cell array of area names, e.g. {'VISp', 'VISl', 'LGd'}
%   block_options   options for trial_block.m (window, bin_s, smoothing, cell_norm, ...)
%   sessions        optional list of session ids; [] or missing = every session in data_dir
%   cache_files     the cache files that exist after this call, one per session
%
%   Each cache file holds:
%     info        everything trial_block returns except Area, plus subject_id, genotype, sex, age_in_days
%     A_<area>    block.Area.<area> for each area (MUA, SingleCell, units)
%   Each area is saved as its own variable, so mean_response.m can load only the areas it needs.
%   (These variable names are the file format of the released cache, so they stay as they are.)
%
%   A session that is already cached with the same block_options and areas is skipped. If the options
%   changed, or an area is missing from the file, the session is made again (with only the areas asked for
%   this time). Sessions without the stimulus are skipped with a message.

% ---- inputs ------------------------------------------------------------------------------------------------
if nargin < 5 || isempty(block_options)
    block_options = struct();                       % no options given: trial_block's defaults
end
if nargin < 6
    sessions = [];                                  % no session list given: every session
end
areas = cellstr(areas);                             % allow 'VISp' as well as {'VISp'}
output_folder = fullfile(cache_dir, stimulus_name); % one sub-folder per stimulus
if ~exist(output_folder, 'dir')
    mkdir(output_folder);                           % make it the first time
end

% ---- the raw session files ---------------------------------------------------------------------------------
session_files = dir(fullfile(data_dir, 'session_*.mat'));
% keep only files named exactly session_<number>.mat
is_session_file = ~cellfun(@isempty, regexp({session_files.name}, '^session_\d+\.mat$'));
session_files = session_files(is_session_file);
% the session id written in each file name
file_session_ids = cellfun(@(name) sscanf(name, 'session_%d.mat'), {session_files.name});
if ~isempty(sessions)
    is_wanted = ismember(file_session_ids, sessions);   % only the sessions asked for
    session_files = session_files(is_wanted);
    file_session_ids = file_session_ids(is_wanted);
end

% ---- one session at a time -----------------------------------------------------------------------------------
cache_files = {};
for session_index = 1:numel(session_files)
    session_id = file_session_ids(session_index);
    cache_file = fullfile(output_folder, sprintf('session_%d.mat', session_id));   % where this session goes

    % skip the session if its cache file was made with the same options and has every area
    if exist(cache_file, 'file') && cache_is_current(cache_file, areas, block_options)
        fprintf('%d: already cached\n', session_id);
        cache_files{end + 1} = cache_file; %#ok<AGROW>
        continue
    end

    start_time = tic;                               % to report how long this session took
    % load only the variables trial_block needs (not the waveforms, eye tracking, opto, ...)
    raw_file = fullfile(session_files(session_index).folder, session_files(session_index).name);
    session_data = load(raw_file, 'units', 'spike_times', 'stim', 'running', 'meta', 'invalid');
    if ~isfield(session_data.stim, stimulus_name)
        fprintf('%d: no %s, skipped\n', session_id, stimulus_name);   % e.g. the two nonstandard sessions
        continue
    end

    % bin, smooth and normalise the spikes of each area: the agreed format of trial_block
    block = trial_block(session_data, stimulus_name, areas, block_options);

    % 'info' is everything except the (large) per-area data, plus a description of the animal
    info = rmfield(block, 'Area');
    info.subject_id = session_data.meta.subject_id; % which animal
    info.genotype = session_data.meta.genotype;     % e.g. 'Sst-IRES-Cre/wt;Ai32(RCL-ChR2(H134R)_EYFP)/wt'
    info.sex = session_data.meta.sex;
    info.age_in_days = session_data.meta.age_in_days;
    info.areas = areas;                             % the areas saved in this file
    info.opt_requested = block_options;             % the options asked for, to tell later if the file is current
    clear session_data                              % free the large raw session before saving

    % put the variables to save in one struct: 'info' and one 'A_<area>' per area
    variables_to_save = struct('info', info);
    units_per_area = zeros(1, numel(areas));
    for area_index = 1:numel(areas)
        area_name = areas{area_index};
        variables_to_save.(['A_' area_name]) = block.Area.(area_name);   % e.g. A_VISp
        units_per_area(area_index) = height(block.Area.(area_name).units);
    end
    save(cache_file, '-struct', 'variables_to_save', '-v7.3');   % each field becomes its own variable
    cache_files{end + 1} = cache_file; %#ok<AGROW>
    fprintf('%d: cached in %.0f s, units per area %s\n', session_id, toc(start_time), mat2str(units_per_area));
end
end

function is_current = cache_is_current(cache_file, areas, block_options)
% True if the cache file was made with the same options and holds every requested area.
is_current = false;
try
    variables_in_file = who('-file', cache_file);   % the variable names, without loading anything
    if ~all(ismember(strcat('A_', areas), variables_in_file))
        return                                      % an area is missing: make the file again
    end
    loaded = load(cache_file, 'info');
    is_current = isequal(loaded.info.opt_requested, block_options);   % the same options
catch
    % a file that cannot be read (e.g. half written) counts as not current, so it is made again
end
end
