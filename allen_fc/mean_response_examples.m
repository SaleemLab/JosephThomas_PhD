%% Mean response curves for any selection of animals, areas, units (clusters) and trials
% Two steps:
%   1. cache_blocks   runs trial_block.m once on every session and saves the result LOCALLY (cache_dir).
%                     It reads the server but never writes to it. Slow the first time (~15-30 s a session),
%                     after that a session already cached with the same settings is skipped.
%   2. mean_response  reads the cache and returns one mean curve (+- SEM) per group, for whatever you select:
%                     which animals / sessions, which areas, which units, which trials, split by any
%                     trial parameter, behavioural state or unit property, averaged over trials, units,
%                     sessions or animals. Its output (R.curves, R.samples) is what you fit models to.
% Run one section at a time. Open helpers/mean_response.m for every option.

%% Settings
here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, 'helpers'));
data_dir = 'Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph';   % read only
cache_dir = fullfile(userpath, 'allen_fc_cache');   % LOCAL (Documents\MATLAB\allen_fc_cache), not in the repo
stim_name = 'dot_motion';
areas = {'VISp', 'VISl', 'VISal', 'VISrl', 'VISam', 'VISpm', 'LGd', 'LP'};

opt = struct();                         % passed to trial_block (see helpers/trial_block.m)
opt.window = [-0.2 1.8];                % s from onset (the dots are on for 1 s)
opt.bin_s = 0.01;
opt.smooth_method = 'gaussian';
opt.smooth_s = 0.02;
opt.cell_norm = 'softnorm';             % 'none' keeps SingleCell in spikes/s
opt.softnorm_c = 5;
opt.state_window = [0 1];               % running / stationary judged while the dots are on
opt.qc_only = true;

%% 1. Cache every session (once). About 1 GB per session for all eight areas; fewer areas = smaller.
cache_blocks(data_dir, cache_dir, stim_name, areas, opt);
% just two sessions, to try things out:  cache_blocks(data_dir, cache_dir, stim_name, areas, opt, [779839471 781842082])
src = fullfile(cache_dir, stim_name);

%% 2. All animals, V1: one curve per dot speed x state, mean +- SEM over sessions
sel = struct('areas', {{'VISp'}}, 'state', [1 2]);
R = mean_response(src, sel, {'Speed_deg_s', 'state'}, struct('resp_window', [0 1]));
plot_mean_response(R, 'state', 'Speed_deg_s');
disp(R.curves(:, {'area', 'Speed_deg_s', 'state', 'n', 'n_units', 'n_trials', 'resp', 'resp_sem'}))

%% 3. Selections: change any of these
sel = struct();
sel.areas = {'VISp', 'LGd'};            % each area gets its own curves (opt.pool_areas = true to merge them)
sel.sessions = [];                      % e.g. [779839471 781842082]; [] = all
sel.subjects = [];                      % animals, by S.meta.subject_id
sel.genotype = {};                      % e.g. {'Sst'} for the Sst-Cre mice
sel.state = 2;                          % stationary only
sel.params = struct('Dir', [0 45]);     % only these directions
sel.units = @(u) u.is_rs;               % regular-spiking units only
R = mean_response(src, sel, {'Speed_deg_s'});
plot_mean_response(R, 'area', 'Speed_deg_s');

%% 4. One or a few clusters (unit_id is unique across the whole dataset)
% Per-unit curves: group by unit_id and average over trials.
sel = struct('areas', {{'VISp'}}, 'sessions', 779839471);
Ru = mean_response(src, sel, {'unit_id', 'Speed_deg_s'}, struct('level', 'trials'));
ids = unique(Ru.curves.unit_id);
sel.unit_ids = ids(1:3);                 % pick some clusters
R = mean_response(src, sel, {'unit_id', 'Speed_deg_s'}, struct('level', 'trials'));
plot_mean_response(R, 'Speed_deg_s', 'unit_id');

%% 5. What the mean is taken over (opt.level)
sel = struct('areas', {{'VISp'}}, 'state', 2);
R_trials = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'trials'));     % every trial pooled
R_units = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'units'));       % every unit counts once
R_sessions = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'sessions')); % every session once
R_subjects = mean_response(src, sel, {'Speed_deg_s'}, struct('level', 'subjects')); % every animal once

%% 6. Other splits: by session (one curve per animal), by cell type, all areas side by side
sel = struct('areas', {{'VISp'}}, 'state', 2, 'params', struct('Speed_deg_s', 128));
R = mean_response(src, sel, {'session_id'});              % one curve per session
plot_mean_response(R);
sel = struct('areas', {areas}, 'state', 2);
R = mean_response(src, sel, {'is_rs'}, struct('level', 'units'));   % RS vs FS, each area
plot_mean_response(R, 'is_rs', 'area');

%% 7. Fitting a model: speed tuning of the V1 response while the dots are on
% R.curves.resp is one number per curve (mean over resp_window), R.samples{g} the curves behind it.
sel = struct('areas', {{'VISp'}}, 'state', [1 2]);
R = mean_response(src, sel, {'Speed_deg_s', 'state'}, struct('resp_window', [0 1]));
% log-Gaussian tuning in log2(speed + 1): baseline + amplitude * exp(-(x - mu)^2 / (2 sd^2))
model = @(p, v) p(1) + p(2) * exp(-(log2(v + 1) - p(3)) .^ 2 / (2 * p(4) ^ 2));
figure; hold on;
colours = {[0.85 0.33 0.10], [0 0.45 0.74]};
names = {'running', 'stationary'};
for s = 1:2
    c = R.curves(R.curves.state == s, :);
    if isempty(c), continue, end
    v = c.Speed_deg_s;
    y = c.resp;
    p0 = [min(y), max(y) - min(y), log2(v(find(y == max(y), 1)) + 1), 2];
    % least squares with base MATLAB's fminsearch. A nearly flat curve gives a huge width: check by eye
    p = fminsearch(@(p) sum((y - model(p, v)) .^ 2), p0, optimset('MaxFunEvals', 1e4, 'MaxIter', 1e4));
    errorbar(log2(v + 1), y, c.resp_sem, 'o', 'Color', colours{s}, 'DisplayName', names{s});
    vv = linspace(0, max(v), 200);
    plot(log2(vv + 1), model(p, vv), '-', 'Color', colours{s}, 'HandleVisibility', 'off');
    fprintf('%s: preferred speed %.0f deg/s, tuning width %.2f octaves\n', names{s}, 2 ^ p(3) - 1, p(4));
end
xticks(log2([0 16 32 64 128 256 512] + 1)); xticklabels(string([0 16 32 64 128 256 512]));
xlabel('dot speed (deg/s)'); ylabel('V1 response, dots on (soft-normed)'); legend; box off;
