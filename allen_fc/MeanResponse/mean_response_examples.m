%% Mean response curves for any selection of animals, areas, units (clusters) and trials
% Two steps:
%   1. cache_trial_blocks  runs trial_block.m once on every session and saves the result LOCALLY
%                          (cache_dir). It reads the server but never writes to it. 10-30 s a session the
%                          first time; after that a session already cached with the same settings is skipped.
%   2. mean_response       reads the cache and returns one mean curve (+- SEM) per group, for whatever you
%                          select: which animals / sessions, areas, units and trials, split by any trial
%                          column, behavioural state or unit property, averaged over trials, units, sessions
%                          or animals. Its output (result.curves, result.sample_curves) is what you fit
%                          models to.
% Run one section at a time (Ctrl+Enter). README.md in this folder explains everything in more detail, and
% the help of mean_response.m lists every option.

%% Settings
this_folder = fileparts(mfilename('fullpath'));     % this script's folder: allen_fc\MeanResponse
addpath(this_folder);                               % cache_trial_blocks, mean_response, plot_mean_response, ...
addpath(fullfile(this_folder, '..', 'helpers'));    % allen_fc\helpers: trial_block and the functions it uses
data_dir = 'Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph';   % read only
cache_dir = fullfile(userpath, 'allen_fc_cache');   % LOCAL (Documents\MATLAB\allen_fc_cache), not in the repo
stimulus_name = 'dot_motion';                       % any stimulus: 'drifting_gratings_75_repeats', 'flashes', ...
areas = {'VISp', 'LGd'};                            % the areas to cache. Adding one later remakes every session

block_options = struct();                           % options for trial_block (see allen_fc\helpers\trial_block.m)
block_options.window = [-0.2 1.8];                  % s from stimulus onset (the dots are on for 1 s)
block_options.bin_s = 0.01;                         % 10 ms bins
block_options.smooth_method = 'gaussian';           % smoothing along time
block_options.smooth_s = 0.02;                      % Gaussian SD, 20 ms
block_options.cell_norm = 'softnorm';               % each unit divided by (its range + 5 spikes/s); 'none' = spikes/s
block_options.softnorm_c = 5;                       % the soft-norm constant
block_options.state_window = [0 1];                 % running / stationary judged while the dots are on
block_options.qc_only = true;                       % only units that pass Allen's quality thresholds
% Changing any of these makes cache_trial_blocks remake every session (the cache remembers the options).

%% 1. Cache every session (once). VISp + LGd for all sessions: ~7 min and ~170 MB
% No access to the server (Z:)? Skip cache_trial_blocks and download the same cache from the GitHub release:
%   download_cache(cache_dir);
cache_trial_blocks(data_dir, cache_dir, stimulus_name, areas, block_options);
% only two sessions, to try things out:
%   cache_trial_blocks(data_dir, cache_dir, stimulus_name, areas, block_options, [779839471 781842082])
cache_folder = fullfile(cache_dir, stimulus_name);  % the folder mean_response reads

%% 2. All animals, V1: one curve per dot speed and state, mean +- SEM over sessions
selection = struct('areas', {{'VISp'}}, 'states', [1 2]);   % V1, running (1) and stationary (2) trials
options = struct('response_window', [0 1]);         % also give the mean over the 1 s the dots are on
result = mean_response(cache_folder, selection, {'Speed_deg_s', 'state'}, options);
plot_mean_response(result, 'state', 'Speed_deg_s'); % colour = state, one panel per speed
disp(result.curves(:, {'area', 'Speed_deg_s', 'state', 'n_samples', 'n_units', 'n_trials', 'window_mean', 'window_sem'}))

%% 3. Selections: change any of these
selection = struct();
selection.areas = {'VISp', 'LGd'};                  % each area gets its own curves (pool_areas = true merges them)
selection.sessions = [];                            % e.g. [779839471 781842082]; [] = all
selection.subjects = [];                            % animals, by their subject_id
selection.genotypes = {};                           % e.g. {'Sst'} for the Sst-Cre mice, {'wt/wt'} for wild types
selection.states = 2;                               % stationary trials only
selection.trial_values = struct('Dir', [0 45]);     % only these directions (any trial column works)
selection.unit_filter = @(units) units.is_rs;       % regular-spiking units only (any units column works)
result = mean_response(cache_folder, selection, {'Speed_deg_s'});   % one curve per speed, per area
plot_mean_response(result, 'area', 'Speed_deg_s');  % colour = area, one panel per speed

%% 4. One or a few clusters (unit_id is unique across the whole dataset)
selection = struct('areas', {{'VISp'}}, 'sessions', 779839471);
options = struct('average_over', 'trials');         % mean +- SEM over each unit's trials
result_all_units = mean_response(cache_folder, selection, {'unit_id', 'Speed_deg_s'}, options);
unit_list = unique(result_all_units.curves.unit_id);   % every V1 unit of this session
selection.unit_ids = unit_list(1:3);                % pick three clusters
result = mean_response(cache_folder, selection, {'unit_id', 'Speed_deg_s'}, options);
plot_mean_response(result, 'Speed_deg_s', 'unit_id');   % one panel per unit, colour = speed

%% 5. What the mean is taken over (options.average_over)
selection = struct('areas', {{'VISp'}}, 'states', 2);
result_trials = mean_response(cache_folder, selection, {'Speed_deg_s'}, struct('average_over', 'trials'));
result_units = mean_response(cache_folder, selection, {'Speed_deg_s'}, struct('average_over', 'units'));
result_sessions = mean_response(cache_folder, selection, {'Speed_deg_s'}, struct('average_over', 'sessions'));
result_subjects = mean_response(cache_folder, selection, {'Speed_deg_s'}, struct('average_over', 'subjects'));

%% 6. Other splits: by session (one curve per animal), by cell type
selection = struct('areas', {{'VISp'}}, 'states', 2, 'trial_values', struct('Speed_deg_s', 128));
result = mean_response(cache_folder, selection, {'session_id'});   % one curve per session
plot_mean_response(result);
selection = struct('areas', {areas}, 'states', 2);
result = mean_response(cache_folder, selection, {'is_rs'}, struct('average_over', 'units'));   % RS vs FS
plot_mean_response(result, 'is_rs', 'area');

%% 7. A random 80% of the sessions (V1, 64 deg/s)
selection = struct('areas', {{'VISp'}}, 'trial_values', struct('Speed_deg_s', 64));
result_all_sessions = mean_response(cache_folder, selection, {}, struct('verbose', false));
contributing_sessions = result_all_sessions.session_ids;   % sessions with V1 units and enough trials
n_to_pick = round(0.8 * numel(contributing_sessions));
rng(1);                                             % the same random draw every time; remove for a new one
selection.sessions = contributing_sessions(randperm(numel(contributing_sessions), n_to_pick));
result = mean_response(cache_folder, selection);

% Many random draws (a bootstrap) need no reloading: pick rows of sample_curves (one row per session)
session_curves = result_all_sessions.sample_curves{1};    % sessions x time
n_draws = 1000;
bootstrap_means = nan(n_draws, numel(result_all_sessions.time));
for draw = 1:n_draws
    picked_rows = randperm(size(session_curves, 1), round(0.8 * size(session_curves, 1)));
    bootstrap_means(draw, :) = mean(session_curves(picked_rows, :), 1, 'omitnan');
end

%% 8. Paired recordings: LGd and V1 from the same sessions, stationary, 64 deg/s
selection = struct('areas', {{'VISp', 'LGd'}}, 'states', 2, 'trial_values', struct('Speed_deg_s', 64));
result = mean_response(cache_folder, selection, {'session_id'}, struct('response_window', [0 1]));
v1_curves = result.curves(strcmp(result.curves.area, 'VISp'), :);    % one row per session
lgd_curves = result.curves(strcmp(result.curves.area, 'LGd'), :);
% the sessions that have both areas, and the row of each in v1_curves and lgd_curves
[paired_sessions, v1_rows, lgd_rows] = intersect(v1_curves.session_id, lgd_curves.session_id);
enough_lgd_units = lgd_curves.n_units(lgd_rows) >= 5;    % optional: drop pairs with very few LGd units
paired_sessions = paired_sessions(enough_lgd_units);
v1_rows = v1_rows(enough_lgd_units);
lgd_rows = lgd_rows(enough_lgd_units);
v1_paired = v1_curves.response_mean(v1_rows, :);    % sessions x time
lgd_paired = lgd_curves.response_mean(lgd_rows, :); % row j of both is the same session, paired_sessions(j)
figure;
plot(lgd_curves.window_mean(lgd_rows), v1_curves.window_mean(v1_rows), 'ko');   % one point per session
xlabel('LGd response'); ylabel('V1 response'); title('paired sessions, stationary, 64 deg/s'); box off;

%% 9. Fitting a model: speed tuning of the V1 response while the dots are on
% result.curves.window_mean is one number per curve (the mean over response_window), and
% result.sample_curves{k} holds the curves behind it.
selection = struct('areas', {{'VISp'}}, 'states', [1 2]);
result = mean_response(cache_folder, selection, {'Speed_deg_s', 'state'}, struct('response_window', [0 1]));
% log-Gaussian tuning in log2(speed):
%   response = baseline + amplitude * exp(-(log2(speed) - log2_preferred)^2 / (2 * width^2))
% parameters = [baseline, amplitude, log2_preferred, width]. Speed 0 (static dots) is a different
% stimulus and has no log, so it is left out of the fit and only plotted at the left for reference.
tuning_model = @(parameters, speed) parameters(1) + parameters(2) * ...
    exp(-(log2(speed) - parameters(3)) .^ 2 / (2 * parameters(4) ^ 2));
state_colours = {[0.85 0.33 0.10], [0 0.45 0.74]};  % running orange, stationary blue
state_names = {'running', 'stationary'};
figure; hold on;
for state = 1:2
    state_curves = result.curves(result.curves.state == state, :);   % one row per speed
    if isempty(state_curves)
        continue
    end
    is_moving = state_curves.Speed_deg_s > 0;       % the moving-dot speeds
    speeds = state_curves.Speed_deg_s(is_moving);
    responses = state_curves.window_mean(is_moving);
    response_sems = state_curves.window_sem(is_moving);
    [~, best_index] = max(responses);               % the speed with the largest response
    % starting guess: baseline, amplitude, preferred speed (log2), width (octaves)
    start_parameters = [min(responses), max(responses) - min(responses), log2(speeds(best_index)), 1.5];
    % least-squares fit with fminsearch (base MATLAB, no toolbox needed)
    sum_squared_error = @(parameters) sum((responses - tuning_model(parameters, speeds)) .^ 2);
    fitted_parameters = fminsearch(sum_squared_error, start_parameters, optimset('MaxFunEvals', 1e4, 'MaxIter', 1e4));

    errorbar(log2(speeds), responses, response_sems, 'o', 'Color', state_colours{state}, ...
        'DisplayName', state_names{state});
    errorbar(3, state_curves.window_mean(~is_moving), state_curves.window_sem(~is_moving), 's', ...
        'Color', state_colours{state}, 'HandleVisibility', 'off');   % static dots, at the left
    smooth_speeds = logspace(log10(min(speeds)), log10(max(speeds)), 200);   % for drawing the fit
    plot(log2(smooth_speeds), tuning_model(fitted_parameters, smooth_speeds), '-', ...
        'Color', state_colours{state}, 'HandleVisibility', 'off');
    fprintf('%s: preferred speed %.0f deg/s, tuning width %.2f octaves\n', ...
        state_names{state}, 2 ^ fitted_parameters(3), abs(fitted_parameters(4)));
end
xticks(log2([8 16 32 64 128 256 512]));
xticklabels({'0 (static)', '16', '32', '64', '128', '256', '512'});
xlabel('dot speed (deg/s)'); ylabel('V1 response, dots on (soft-normed)'); legend; box off;

%% 10. Reading a cache file yourself
cache_file = fullfile(cache_folder, 'session_779839471.mat');
whos('-file', cache_file)                           % info, A_VISp, A_LGd
loaded = load(cache_file, 'info', 'A_VISp');        % load only what you need
trials = loaded.info.Trials;                        % one row per trial: onset, Dir, Speed_deg_s, state, ...
v1_responses = loaded.A_VISp.SingleCell;            % trials x time x units, normalised
v1_units = loaded.A_VISp.units;                     % one row per unit (per page of v1_responses)
time = loaded.info.t;                               % centre of each time bin, s from stimulus onset
is_chosen_trial = trials.Speed_deg_s == 64 & trials.state == 2;   % stationary trials at 64 deg/s
unit_means = mean(v1_responses(is_chosen_trial, :, :), 1, 'omitnan');   % mean over trials: 1 x time x units
population_mean = mean(unit_means, 3, 'omitnan');   % then over units: 1 x time
figure; plot(time, population_mean);
xlabel('time from stimulus onset (s)'); title('session 779839471, V1, 64 deg/s, stationary'); box off;
