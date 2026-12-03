%% Mean response curves for any selection of animals, areas, units (clusters) and trials
% Two steps:
%   1. cache_blocks   runs trial_block.m once on every session and saves the result LOCALLY (cache_dir).
%                     It reads the server but never writes to it. ~10-30 s a session the first time; after
%                     that a session already cached with the same settings is skipped.
%   2. mean_response  reads the cache and returns one mean curve (+- SEM) per group, for whatever you select:
%                     which animals / sessions, which areas, which units, which trials, split by any
%                     trial parameter, behavioural state or unit property, averaged over trials, units,
%                     sessions or animals. Its output (R.curves, R.samples) is what you fit models to.
% Run one section at a time (Ctrl+Enter). README.md in this folder explains everything in more detail, and
% mean_response.m lists every option.

%% Settings
here = fileparts(mfilename('fullpath'));         % this script's folder: allen_fc\MeanResponse
addpath(here);                                   % cache_blocks, mean_response, plot_mean_response, download_cache
addpath(fullfile(here, '..', 'helpers'));        % allen_fc\helpers: trial_block and the functions it uses
data_dir = 'Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph';   % read only
cache_dir = fullfile(userpath, 'allen_fc_cache');   % LOCAL (Documents\MATLAB\allen_fc_cache), not in the repo
stim_name = 'dot_motion';                        % any stimulus: 'drifting_gratings_75_repeats', 'flashes', ...
areas = {'VISp', 'LGd'};                         % the areas to cache. Adding one later rebuilds every session

opt = struct();                                  % passed to trial_block (see allen_fc\helpers\trial_block.m)
opt.window = [-0.2 1.8];                         % s from onset (the dots are on for 1 s)
opt.bin_s = 0.01;                                % 10 ms bins
opt.smooth_method = 'gaussian';                  % smoothing along time
opt.smooth_s = 0.02;                             % Gaussian SD, 20 ms
opt.cell_norm = 'softnorm';                      % each unit divided by (its range + 5 spikes/s); 'none' = spikes/s
opt.softnorm_c = 5;                              % the soft-norm constant
opt.state_window = [0 1];                        % running / stationary judged while the dots are on
opt.qc_only = true;                              % only units passing Allen's quality thresholds
% Changing any of these makes cache_blocks rebuild every session (the cache remembers the settings).

%% 1. Cache every session (once). VISp + LGd for all sessions: ~7 min and ~170 MB
% No access to the server (Z:)? Skip cache_blocks and download the same cache from the GitHub release:
%   download_cache(cache_dir);
cache_blocks(data_dir, cache_dir, stim_name, areas, opt);
% just two sessions, to try things out:  cache_blocks(data_dir, cache_dir, stim_name, areas, opt, [779839471 781842082])
src = fullfile(cache_dir, stim_name);            % the folder mean_response reads

%% 2. All animals, V1: one curve per dot speed x state, mean +- SEM over sessions
sel = struct('areas', {{'VISp'}}, 'state', [1 2]);   % V1, running (1) and stationary (2) trials
% one curve per combination of speed and state; resp = mean over the 1 s the dots are on
R = mean_response(src, sel, {'Speed_deg_s', 'state'}, struct('resp_window', [0 1]));
plot_mean_response(R, 'state', 'Speed_deg_s');   % colour = state, one panel per speed
disp(R.curves(:, {'area', 'Speed_deg_s', 'state', 'n', 'n_units', 'n_trials', 'resp', 'resp_sem'}))

%% 3. Selections: change any of these
sel = struct();
sel.areas = {'VISp', 'LGd'};                     % each area gets its own curves (opt.pool_areas = true to merge them)
sel.sessions = [];                               % e.g. [779839471 781842082]; [] = all
sel.subjects = [];                               % animals, by S.meta.subject_id
sel.genotype = {};                               % e.g. {'Sst'} for the Sst-Cre mice, {'wt/wt'} for wild types
sel.state = 2;                                   % stationary only
sel.params = struct('Dir', [0 45]);              % only these directions (any trial column works)
sel.units = @(u) u.is_rs;                        % regular-spiking units only (any units column works)
R = mean_response(src, sel, {'Speed_deg_s'});    % one curve per speed, per area
plot_mean_response(R, 'area', 'Speed_deg_s');    % colour = area, one panel per speed

%% 4. One or a few clusters (unit_id is unique across the whole dataset)
sel = struct('areas', {{'VISp'}}, 'sessions', 779839471);
% one curve per unit and speed; level 'trials' = mean +- SEM over that unit's trials
Ru = mean_response(src, sel, {'unit_id', 'Speed_deg_s'}, struct('level', 'trials'));
ids = unique(Ru.curves.unit_id);                 % every V1 unit of this session
sel.unit_ids = ids(1:3);                         % pick some clusters
R = mean_response(src, sel, {'unit_id', 'Speed_deg_s'}, struct('level', 'trials'));
plot_mean_response(R, 'Speed_deg_s', 'unit_id'); % one panel per unit, colour = speed

%% 5. What the mean is taken over (opt.level)
sel = struct('areas', {{'VISp'}}, 'state', 2);
R_trials = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'trials'));     % every trial pooled
R_units = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'units'));       % every unit counts once
R_sessions = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'sessions')); % every session once
R_subjects = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'subjects')); % every animal once

%% 6. Other splits: by session (one curve per animal), by cell type
sel = struct('areas', {{'VISp'}}, 'state', 2, 'params', struct('Speed_deg_s', 128));
R = mean_response(src, sel, {'session_id'});     % one curve per session
plot_mean_response(R);
sel = struct('areas', {areas}, 'state', 2);
R = mean_response(src, sel, {'is_rs'}, struct('level', 'units'));   % RS vs FS, in each area
plot_mean_response(R, 'is_rs', 'area');

%% 7. A random 80% of the sessions (V1, 64 deg/s)
sel = struct('areas', {{'VISp'}}, 'params', struct('Speed_deg_s', 64));
Rall = mean_response(src, sel, {}, struct('verbose', false));   % every session, to find which contribute
ids = Rall.session_ids;                          % sessions with V1 units and enough trials
rng(1);                                          % the same draw every time; remove for a new draw
pick = ids(randperm(numel(ids), round(0.8 * numel(ids))));   % 80% of them, without repeats
sel.sessions = pick;                             % restrict to those
R = mean_response(src, sel);
% Many draws (bootstrap): no need to reload, pick rows of Rall.samples{1} (one row per session)
Y = Rall.samples{1};
boot = nan(1000, numel(Rall.t));
for b = 1:1000
    rows = randperm(size(Y, 1), round(0.8 * size(Y, 1)));   % a random 80% of the sessions
    boot(b, :) = mean(Y(rows, :), 1, 'omitnan');            % their mean curve
end

%% 8. Paired recordings: LGd and V1 from the same sessions, stationary, 64 deg/s
sel = struct('areas', {{'VISp', 'LGd'}}, 'state', 2, 'params', struct('Speed_deg_s', 64));
R = mean_response(src, sel, {'session_id'}, struct('resp_window', [0 1]));   % one curve per session and area
C = R.curves;
v1 = C(strcmp(C.area, 'VISp'), :);               % the V1 curves
lgd = C(strcmp(C.area, 'LGd'), :);               % the LGd curves
[paired, iv, il] = intersect(v1.session_id, lgd.session_id);   % sessions that have both
keep = lgd.n_units(il) >= 5;                     % optional: drop pairs with very few LGd units
paired = paired(keep); iv = iv(keep); il = il(keep);
V1 = v1.curve(iv, :);                            % sessions x time
LGd = lgd.curve(il, :);                          % row j of V1 and LGd is the same session, paired(j)
figure; plot(lgd.resp(il), v1.resp(iv), 'ko');   % one point per paired session
xlabel('LGd response'); ylabel('V1 response'); title('paired sessions, stationary, 64 deg/s'); box off;

%% 9. Fitting a model: speed tuning of the V1 response while the dots are on
% R.curves.resp is one number per curve (mean over resp_window), R.samples{g} the curves behind it.
sel = struct('areas', {{'VISp'}}, 'state', [1 2]);
R = mean_response(src, sel, {'Speed_deg_s', 'state'}, struct('resp_window', [0 1]));
% log-Gaussian tuning in log2(speed): baseline + amplitude * exp(-(log2(v) - mu)^2 / (2 sd^2))
% Speed 0 (static dots) is left out of the fit: it is a different stimulus and has no log. It is plotted
% on its own at the left as a reference.
model = @(p, v) p(1) + p(2) * exp(-(log2(v) - p(3)) .^ 2 / (2 * p(4) ^ 2));
figure; hold on;
colours = {[0.85 0.33 0.10], [0 0.45 0.74]};     % running orange, stationary blue
names = {'running', 'stationary'};
for s = 1:2
    c = R.curves(R.curves.state == s, :);        % the curves of this state, one per speed
    if isempty(c), continue, end
    moving = c.Speed_deg_s > 0;                  % the moving-dot speeds
    v = c.Speed_deg_s(moving);                   % speeds
    y = c.resp(moving);                          % responses
    [~, k] = max(y);                             % the speed with the largest response
    p0 = [min(y), max(y) - min(y), log2(v(k)), 1.5];   % starting guess: base, amplitude, peak, width
    % least squares with base MATLAB's fminsearch (no toolbox needed)
    p = fminsearch(@(p) sum((y - model(p, v)) .^ 2), p0, optimset('MaxFunEvals', 1e4, 'MaxIter', 1e4));
    errorbar(log2(v), y, c.resp_sem(moving), 'o', 'Color', colours{s}, 'DisplayName', names{s});
    errorbar(3, c.resp(~moving), c.resp_sem(~moving), 's', 'Color', colours{s}, 'HandleVisibility', 'off');
    vv = logspace(log10(min(v)), log10(max(v)), 200);   % a smooth curve between the tested speeds
    plot(log2(vv), model(p, vv), '-', 'Color', colours{s}, 'HandleVisibility', 'off');
    fprintf('%s: preferred speed %.0f deg/s, tuning width %.2f octaves\n', names{s}, 2 ^ p(3), abs(p(4)));
end
xticks(log2([8 16 32 64 128 256 512])); xticklabels({'0 (static)', '16', '32', '64', '128', '256', '512'});
xlabel('dot speed (deg/s)'); ylabel('V1 response, dots on (soft-normed)'); legend; box off;

%% 10. Reading a cache file yourself
f = fullfile(src, 'session_779839471.mat');
whos('-file', f)                                 % info, A_VISp, A_LGd
L = load(f, 'info', 'A_VISp');                   % load only what you need
tr = L.info.Trials;                              % one row per trial: onset, Dir, Speed_deg_s, state, ...
X = L.A_VISp.SingleCell;                         % trials x time x units, normalised
U = L.A_VISp.units;                              % one row per unit (page of X)
t = L.info.t;                                    % time of each bin, s from onset
use = tr.Speed_deg_s == 64 & tr.state == 2;      % stationary trials at 64 deg/s
pop = mean(mean(X(use, :, :), 1, 'omitnan'), 3, 'omitnan');   % average over trials, then units
figure; plot(t, pop); xlabel('s from onset'); title('session 779839471, V1, 64 deg/s, stationary'); box off;
