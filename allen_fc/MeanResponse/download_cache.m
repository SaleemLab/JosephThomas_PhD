function cache_folder = download_cache(cache_dir, download_options)
%DOWNLOAD_CACHE  Download the ready-made cache from the GitHub release, to work without the server (Z:).
%
%   cache_folder = download_cache()                  into fullfile(userpath, 'allen_fc_cache')
%   cache_folder = download_cache('D:\my_cache')     into another local folder
%   cache_folder = download_cache([], struct('force', true))   download again even if it is already there
%   cache_folder = download_cache([], struct('zip_file', 'C:\Downloads\allen_fc_cache_dot_motion_VISp_LGd.zip'))
%                                                    unpack a zip you downloaded yourself (from the browser)
%
%   cache_folder      the folder to give mean_response: fullfile(cache_dir, 'dot_motion')
%   cache_dir         local folder the cache is unpacked into ([] = fullfile(userpath, 'allen_fc_cache'))
%   download_options  any of these fields (defaults in brackets):
%                       tag       ['cache-dot_motion-VISp-LGd-v1']             the release tag on GitHub
%                       asset     ['allen_fc_cache_dot_motion_VISp_LGd.zip']   the file attached to it
%                       repo      ['SaleemLab/JosephThomas_PhD']
%                       force     [false]   true = download and unpack even if the cache is already there
%                       zip_file  ['']      a zip already on disk, unpacked instead of downloading
%
%   The release holds dot_motion for VISp and LGd in the 24 standard sessions (~170 MB), made with the
%   settings in mean_response_examples.m (CACHE_INFO.txt in the zip lists them). Afterwards:
%     result = mean_response(cache_folder, struct('areas', {{'VISp'}}), {'Speed_deg_s'});
%   A cache with other areas, stimuli or settings needs the raw session files (cache_trial_blocks.m).

% ---- inputs ------------------------------------------------------------------------------------------------
if nargin < 1 || isempty(cache_dir)
    cache_dir = fullfile(userpath, 'allen_fc_cache');   % the same default as mean_response_examples.m
end
if nargin < 2
    download_options = struct();
end
% the defaults, replaced by any field the caller gave
settings = struct( ...
    'tag', 'cache-dot_motion-VISp-LGd-v1', ...
    'asset', 'allen_fc_cache_dot_motion_VISp_LGd.zip', ...
    'repo', 'SaleemLab/JosephThomas_PhD', ...
    'force', false, ...
    'zip_file', '');
given_fields = fieldnames(download_options);
for field_index = 1:numel(given_fields)
    settings.(given_fields{field_index}) = download_options.(given_fields{field_index});
end
cache_folder = fullfile(cache_dir, 'dot_motion');   % where the session files end up

% ---- already there? ----------------------------------------------------------------------------------------
existing_files = dir(fullfile(cache_folder, 'session_*.mat'));
if ~isempty(existing_files) && ~settings.force && isempty(settings.zip_file)
    fprintf('download_cache: %d session files already in %s (force = true to download again)\n', ...
        numel(existing_files), cache_folder);
    return
end
if ~exist(cache_dir, 'dir')
    mkdir(cache_dir);                               % make the local folder the first time
end

% ---- get the zip -------------------------------------------------------------------------------------------
if isempty(settings.zip_file)
    url = sprintf('https://github.com/%s/releases/download/%s/%s', settings.repo, settings.tag, settings.asset);
    zip_file = [tempname, '.zip'];                  % a temporary file, deleted after unpacking
    fprintf('download_cache: downloading %s (~170 MB)...\n', url);
    % websave follows GitHub's redirect to its file server; allow up to 10 minutes for a slow connection
    websave(zip_file, url, weboptions('Timeout', 600));
    delete_zip_afterwards = true;
else
    zip_file = settings.zip_file;                   % the user's own download: unpack it, but keep it
    delete_zip_afterwards = false;
end

% ---- unpack ------------------------------------------------------------------------------------------------
unpacked_files = unzip(zip_file, cache_dir);        % gives cache_dir\dot_motion\session_*.mat and CACHE_INFO.txt
if delete_zip_afterwards
    delete(zip_file);                               % remove the temporary download
end
n_session_files = sum(endsWith(unpacked_files, '.mat'));
fprintf('download_cache: %d session files in %s\n', n_session_files, cache_folder);
end
