function src = download_cache(cache_dir, opt)
%DOWNLOAD_CACHE  Download the ready-made cache from the GitHub release, for use without the server (Z:).
%
%   src = download_cache()                         into fullfile(userpath, 'allen_fc_cache')
%   src = download_cache('D:\my_cache')            into another local folder
%   src = download_cache([], struct('force', true))   download again even if it is already there
%   src = download_cache([], struct('zip_file', 'C:\Downloads\allen_fc_cache_dot_motion_VISp_LGd.zip'))
%                                                   unpack a zip you downloaded yourself (from the browser)
%
%   src        the folder to give mean_response: fullfile(cache_dir, 'dot_motion')
%   cache_dir  local folder the cache is unpacked into ([] = fullfile(userpath, 'allen_fc_cache'))
%   opt        any of these fields (defaults in brackets):
%                tag       ['cache-dot_motion-VISp-LGd-v1']   the release tag on GitHub
%                asset     ['allen_fc_cache_dot_motion_VISp_LGd.zip']   the file attached to that release
%                repo      ['SaleemLab/JosephThomas_PhD']
%                force     [false]   true = download and unpack even if the cache is already there
%                zip_file  ['']      a zip already on disk: unpacked instead of downloading
%
%   The release holds dot_motion for VISp and LGd in the 24 standard sessions (~170 MB), made with the
%   settings in mean_response_examples.m (CACHE_INFO.txt in the zip lists them). After unpacking:
%     R = mean_response(src, struct('areas', {{'VISp'}}), {'Speed_deg_s'});
%   Building a cache with other areas, stimuli or settings needs the raw session files (cache_blocks.m).

% ---- inputs ---------------------------------------------------------------------------------------
if nargin < 1 || isempty(cache_dir)
    cache_dir = fullfile(userpath, 'allen_fc_cache');   % the same default as mean_response_examples.m
end
o = struct('tag', 'cache-dot_motion-VISp-LGd-v1', 'asset', 'allen_fc_cache_dot_motion_VISp_LGd.zip', ...
    'repo', 'SaleemLab/JosephThomas_PhD', 'force', false, 'zip_file', '');
if nargin == 2
    for f = fieldnames(opt)'
        o.(f{1}) = opt.(f{1});                   % overwrite the defaults that were given
    end
end
src = fullfile(cache_dir, 'dot_motion');         % where the session files end up

% ---- already there? -----------------------------------------------------------------------------------
existing = dir(fullfile(src, 'session_*.mat'));
if ~isempty(existing) && ~o.force && isempty(o.zip_file)
    fprintf('download_cache: %d session files already in %s (force = true to download again)\n', ...
        numel(existing), src);
    return
end
if ~exist(cache_dir, 'dir')
    mkdir(cache_dir);                            % make the local folder the first time
end

% ---- get the zip ------------------------------------------------------------------------------------
if isempty(o.zip_file)
    url = sprintf('https://github.com/%s/releases/download/%s/%s', o.repo, o.tag, o.asset);
    zip_file = [tempname, '.zip'];               % a temporary file, deleted after unpacking
    fprintf('download_cache: downloading %s (~170 MB)...\n', url);
    w = weboptions('Timeout', 600);              % allow up to 10 min for a slow connection
    websave(zip_file, url, w);                   % GitHub redirects to its file server; websave follows
    cleanup = onCleanup(@() delete(zip_file));   % delete the zip at the end, even after an error
else
    zip_file = o.zip_file;                       % the user's own download: unpack, but do not delete it
end

% ---- unpack -------------------------------------------------------------------------------------------
files = unzip(zip_file, cache_dir);              % gives cache_dir\dot_motion\session_*.mat and CACHE_INFO.txt
n = sum(endsWith(files, '.mat'));
fprintf('download_cache: %d session files in %s\n', n, src);
end
