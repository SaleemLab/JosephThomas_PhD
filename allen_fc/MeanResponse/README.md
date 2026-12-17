# Mean response curves: `mean_response` and its cache

This code gathers responses across sessions (animals), areas, units (clusters) and trials, for any selection you make. For each group it returns a mean curve with its SEM. The curves, and the per-session (or per-unit, per-trial, per-animal) curves behind them, are ready for model fitting.

It builds on the agreed format from `trial_block.m` (in `allen_fc/helpers/`; see [`allen_fc/README.md`](../README.md)) and leaves the existing scripts as they are.

**No access to the server?** Download the ready-made cache, [`allen_fc_cache_dot_motion_VISp_LGd.zip`](https://github.com/SaleemLab/JosephThomas_PhD/releases/download/cache-dot_motion-VISp-LGd-v1/allen_fc_cache_dot_motion_VISp_LGd.zip), from the [release `cache-dot_motion-VISp-LGd-v1`](https://github.com/SaleemLab/JosephThomas_PhD/releases/tag/cache-dot_motion-VISp-LGd-v1). Or run `download_cache()` in MATLAB ([details below](#working-without-the-server-the-release-cache)).

Everything is in this folder, `allen_fc/MeanResponse/`:

| File | What it does |
|---|---|
| `mean_response_examples.m` | **Start here.** One section per kind of query; run them one at a time |
| `cache_trial_blocks.m` | runs `trial_block` once on every session and saves the result locally |
| `mean_response.m` | selects, splits and averages, and returns the mean curves |
| `plot_mean_response.m` | plots what `mean_response` returns: the mean as a line, ± SEM as a shaded band |
| `download_cache.m` | downloads the ready-made cache from the GitHub release, for working without the server |

The code needs two folders on the MATLAB path: this one, and `allen_fc/helpers/` (for `trial_block` and the functions it uses). The examples script adds both.

**Coding style.** Variable names are full words, e.g. `response_mean` and `trial_is_selected`. Every step is commented. The code uses plain functions, structs and tables, and standard MATLAB functions (`mean`, `std`, `findgroups`, `fill`, `fminsearch`), with no object-oriented code.

## How it works

**Step 1: cache.** A raw session file takes 10–60 s to load, and there are 26 of them (14 GB). `cache_trial_blocks` loads each session once and runs `trial_block` on it, which bins, smooths and normalises the spikes. It saves the result as a small local file. After that, every query reads only these files and takes seconds.

**Step 2: query.** `result = mean_response(cache_folder, selection, group_by, options)` goes through the cached sessions. You tell it four things:

- **`selection`**: what goes in (sessions, animals, genotypes, areas, units, trials)
- **`group_by`**: how to split it, with one curve per combination (e.g. speed × state)
- **`options.average_over`**: what one sample is (trials, units, sessions or animals), and so what the mean and SEM are taken over
- **other `options`**: MUA or single cells, the minimum number of trials, a response window

**How the mean and SEM are calculated.** Take the default, `average_over = 'sessions'`:

1. In each session, each selected unit is averaged over the selected trials of the group.
2. Those unit curves are averaged into one curve per session.
3. `response_mean` is the mean of the session curves. `response_sem` is `std / sqrt(n)` across sessions, bin by bin.

So every session counts equally, and the SEM shows the variation between animals. The other settings of `average_over` change only what one sample is (see below).

## Where things are

| | |
|---|---|
| `Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph\` | the raw session files. **Read only:** nothing in this code writes there |
| `Documents\MATLAB\allen_fc_cache\<stimulus>\session_<id>.mat` | the cache (`fullfile(userpath, 'allen_fc_cache')`), local and outside the repo |
| GitHub release `cache-dot_motion-VISp-LGd-v1` | the same cache as a zip, for anyone without the server (next section) |

The cache holds `dot_motion` for **VISp and LGd** in all 24 standard sessions (173 MB). Two sessions, 766640955 and 767871931, have nonstandard dot motion. They have no `dot_motion` and are skipped.

V1 has units in 22 sessions (1,597 units). LGd has units in only 11 (334 units), and three of those have very few (2, 6 and 9 units). A session with no units in an area just doesn't add to that area's curves.

## Working without the server: the release cache

You don't need `Z:` to analyse the data. `mean_response` reads only the cache, and a ready-made cache is attached to the repository's GitHub release [**`cache-dot_motion-VISp-LGd-v1`**](https://github.com/SaleemLab/JosephThomas_PhD/releases/tag/cache-dot_motion-VISp-LGd-v1):

| | |
|---|---|
| File | `allen_fc_cache_dot_motion_VISp_LGd.zip` (172 MB) |
| Contents | `dot_motion/session_<id>.mat` for the 24 standard sessions, VISp and LGd, plus `CACHE_INFO.txt` listing the settings and units per session |
| Settings | those in `mean_response_examples.m`: window −0.2 to 1.8 s, 10 ms bins, 20 ms Gaussian smoothing, soft-norm (c = 5), state judged over 0–1 s, QC-pass units |

**Getting it from MATLAB.** This downloads the zip, unpacks it into `Documents\MATLAB\allen_fc_cache` and deletes the zip:

```matlab
addpath(this_folder);                              % this_folder = the allen_fc\MeanResponse folder
addpath(fullfile(this_folder, '..', 'helpers'));   % allen_fc\helpers
cache_folder = download_cache();                   % returns fullfile(userpath, 'allen_fc_cache', 'dot_motion')
result = mean_response(cache_folder, struct('areas', {{'VISp'}}, 'states', 2), {'Speed_deg_s'});
```

If the cache is already there, it does nothing. Use `download_cache('D:\somewhere')` for another folder, or `download_cache([], struct('force', true))` to download it again.

**Getting it from the browser.** [Download the zip](https://github.com/SaleemLab/JosephThomas_PhD/releases/download/cache-dot_motion-VISp-LGd-v1/allen_fc_cache_dot_motion_VISp_LGd.zip), or open the repository's **Releases** page → `cache-dot_motion-VISp-LGd-v1`. Then unzip it into your cache folder yourself, or let MATLAB do it:

```matlab
cache_folder = download_cache([], struct('zip_file', 'C:\Users\me\Downloads\allen_fc_cache_dot_motion_VISp_LGd.zip'));
```

After that, use `cache_folder` in every recipe below. Skip section 1 of `mean_response_examples.m` and run the other sections as they are; `cache_dir` there is the same default folder.

**What you can't do without the raw files.** You can't add an area (e.g. LP), a stimulus (e.g. gratings) or other settings: those need `cache_trial_blocks` and the `session_<id>.mat` files. If you get the raw files later, `cache_trial_blocks` recognises the downloaded files (same settings, same areas) and skips them.

**Making a new release** (for whoever has the server):

1. Build the cache with `cache_trial_blocks`.
2. Zip `dot_motion\` and `CACHE_INFO.txt` from the cache folder.
3. Create a GitHub release with a new tag (e.g. `cache-dot_motion-VISp-LGd-LP-v2`) and attach the zip.
4. Pass the new names to `download_cache` with `struct('tag', ..., 'asset', ...)`, or change its defaults.

The repository is public, so anyone can download the release.

## Setting up

```matlab
this_folder = fileparts(mfilename('fullpath'));    % or the path to allen_fc\MeanResponse
addpath(this_folder);                              % cache_trial_blocks, mean_response, plot_mean_response, download_cache
addpath(fullfile(this_folder, '..', 'helpers'));   % allen_fc\helpers: trial_block and the functions it uses
data_dir  = 'Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph';
cache_dir = fullfile(userpath, 'allen_fc_cache');
cache_folder = fullfile(cache_dir, 'dot_motion'); % the folder mean_response reads
```

To add areas or another stimulus, run `cache_trial_blocks` again:

```matlab
block_options = struct('window', [-0.2 1.8], 'bin_s', 0.01, 'smooth_method', 'gaussian', 'smooth_s', 0.02, ...
                       'cell_norm', 'softnorm', 'softnorm_c', 5, 'state_window', [0 1], 'qc_only', true);
cache_trial_blocks(data_dir, cache_dir, 'dot_motion', {'VISp', 'LGd', 'VISl', 'LP'}, block_options);   % more areas
cache_trial_blocks(data_dir, cache_dir, 'drifting_gratings_75_repeats', {'VISp', 'LGd'}, block_options);  % another stimulus
cache_trial_blocks(data_dir, cache_dir, 'dot_motion', {'VISp'}, block_options, [779839471 781842082]);   % two sessions only
```

The cache remembers the options it was made with. Called again with the same options and areas, it skips the session. If the options change or an area is missing, it makes that session again, with only the areas asked for this time. So list every area you want in one call.

For gratings, use a window that covers the 2 s stimulus, e.g. `block_options.window = [-0.5 2.5]` and `block_options.state_window = [0 2]`. Different options for the same stimulus need their own `cache_dir`, because all the sessions in one folder must share one time axis.

## Making a selection: `selection`

Every field is optional; a missing field means "everything".

| Field | Example | Keeps |
|---|---|---|
| `areas` | `{'VISp', 'LGd'}` | these areas, each with its own curves (default `{'VISp'}`) |
| `sessions` | `[779839471 781842082]` | these sessions |
| `subjects` | `[760960650]` | these animals (`S.meta.subject_id`) |
| `genotypes` | `{'Sst'}`, `{'Pvalb', 'Vip'}`, `{'wt/wt'}` | sessions whose genotype contains any of these texts |
| `states` | `2`, `[1 2]` | 1 = running, 2 = stationary, 0 = neither |
| `trial_values` | `struct('Speed_deg_s', 64, 'Dir', [0 45])` | trials with these values (any trial column) |
| `trial_filter` | `@(trials) trials.mean_speed_cm_s > 10` | trials for which your own rule is true |
| `unit_ids` | `[951011262 951011300]` | these clusters (`unit_id` is unique across the dataset) |
| `unit_filter` | `@(units) units.is_rs & units.snr > 2` | units for which your own rule is true (any `units` column) |

Trial columns for `dot_motion` are `onset`, `duration`, `Dir`, `Speed`, `Speed_deg_s`, `condition`, `block`, `state`, `mean_speed_cm_s`, `frac_running` and `frac_still`. Unit columns are everything in `S.units` (see [`allen_fc/README.md`](../README.md)), e.g. `is_rs`, `probe`, `firing_rate`, `snr` and `v1_depth_norm`.

`selection` is a struct, and a cell array inside `struct(...)` needs double braces: `struct('areas', {{'VISp'}})`. You can also build it field by field: `selection = struct(); selection.areas = {'VISp'};`.

## Splitting: `group_by`

A cell array of names. You get one curve per combination of their values. Each name can be:

- **a trial column**: `'Speed_deg_s'`, `'Dir'`, `'state'`, `'condition'`, and for gratings `'orientation'` or `'contrast'`
- **a unit column**: `'is_rs'` (RS vs FS), `'probe'`, or `'unit_id'` (one curve per cluster)
- **a session field**: `'session_id'` (one curve per session), `'subject_id'`, `'genotype'`, `'area'`

`{}` gives one curve per area from everything selected. Areas always stay apart unless `options.pool_areas = true`.

## What the mean is over: `options.average_over`

| `average_over` | One sample is | Use it for |
|---|---|---|
| `'sessions'` (default) | a session's curve (the mean of its unit curves) | the usual mean ± SEM across animals |
| `'subjects'` | an animal's curve (the mean of its session curves) | the same here, since each animal has one session |
| `'units'` | one unit's curve (the mean over its trials) | every unit counts once; SEM over units |
| `'trials'` | one trial's population curve (the mean over units) | pooled trials, SEM over trials; one unit's own PSTH |

## Other options

| Field | Default | Meaning |
|---|---|---|
| `signal` | `'SingleCell'` | units as normalised by `trial_block` (soft-norm), averaged so each counts equally. `'MUA'` is the area's summed rate in spikes/s; unit selections don't apply to it |
| `min_trials` | `5` | a session adds to a curve only if it has at least this many trials in it |
| `response_window` | `[]` | e.g. `[0 1]`: also return `window_mean`, the mean over that window, with `window_sem`. Good for tuning curves |
| `pool_areas` | `false` | put the units of all selected areas together |
| `verbose` | `true` | print each session used |

## What comes back: `result`

| Field | Contents |
|---|---|
| `result.time` | centre of each time bin, s from stimulus onset |
| `result.curves` | table, one row per curve. Columns: the group values, then `response_mean` (1 × n_time), `response_sem`, `n_samples`, `n_sessions`, `n_subjects`, `n_units`, `n_trials`, and `window_mean` / `window_sem` if `response_window` was set |
| `result.sample_curves{k}` | the curves behind row `k` of `result.curves` (n_samples × n_time), e.g. one per session |
| `result.sample_info{k}` | which session, animal or unit each of those samples is |
| `result.session_ids` | sessions that added to at least one curve |
| `result.selection`, `result.group_by`, `result.options` | the inputs, with every default filled in |

The columns can be used directly. For example, `result.curves.response_mean(result.curves.state == 2, :)` gives the stationary curves.

`plot_mean_response(result, colour_by, panel_by)` draws them. For example, `plot_mean_response(result, 'state', 'Speed_deg_s')` colours by state, with one panel per speed.

## Recipes

All of these assume the setup above.

**All animals, V1, one curve per speed and state:**
```matlab
selection = struct('areas', {{'VISp'}}, 'states', [1 2]);
result = mean_response(cache_folder, selection, {'Speed_deg_s', 'state'}, struct('response_window', [0 1]));
plot_mean_response(result, 'state', 'Speed_deg_s');
```

**A subset of speeds, stationary only:**
```matlab
selection = struct('areas', {{'VISp'}}, 'states', 2, 'trial_values', struct('Speed_deg_s', [16 64 256]));
result = mean_response(cache_folder, selection, {'Speed_deg_s'});
```

**A subset of sessions, animals or genotypes:**
```matlab
selection = struct('areas', {{'VISp'}}, 'sessions', [779839471 781842082 768515987]);
selection = struct('areas', {{'VISp'}}, 'subjects', [760960650]);
selection = struct('areas', {{'VISp'}}, 'genotypes', {{'Sst'}});
```

**A random 80% of the sessions:**
```matlab
selection = struct('areas', {{'VISp'}}, 'trial_values', struct('Speed_deg_s', 64));
result_all_sessions = mean_response(cache_folder, selection);       % first, every session that contributes
contributing_sessions = result_all_sessions.session_ids;
n_to_pick = round(0.8 * numel(contributing_sessions));
selection.sessions = contributing_sessions(randperm(numel(contributing_sessions), n_to_pick));
result = mean_response(cache_folder, selection);
```
For many draws (a bootstrap), take random rows of `result_all_sessions.sample_curves{1}` (one row per session) instead of calling `mean_response` again. Section 7 of the examples does this.

**Several areas side by side:**
```matlab
selection = struct('areas', {{'VISp', 'LGd'}}, 'states', 2);
result = mean_response(cache_folder, selection, {'Speed_deg_s'});
plot_mean_response(result, 'area', 'Speed_deg_s');
```

**Paired recordings: LGd and V1 from the same sessions:**
```matlab
selection = struct('areas', {{'VISp', 'LGd'}}, 'states', 2, 'trial_values', struct('Speed_deg_s', 64));
result = mean_response(cache_folder, selection, {'session_id'}, struct('response_window', [0 1]));
v1_curves  = result.curves(strcmp(result.curves.area, 'VISp'), :);
lgd_curves = result.curves(strcmp(result.curves.area, 'LGd'), :);
[paired_sessions, v1_rows, lgd_rows] = intersect(v1_curves.session_id, lgd_curves.session_id);   % sessions with both
v1_paired  = v1_curves.response_mean(v1_rows, :);     % row j of both is the same session
lgd_paired = lgd_curves.response_mean(lgd_rows, :);
```
At 64 deg/s, stationary, this gives 7 pairs. Two more sessions have both areas but fewer than 5 such trials. Use `lgd_curves.n_units(lgd_rows)` to drop pairs with very few LGd units. For several speeds or states at once, put them in `group_by` too, e.g. `{'session_id', 'Speed_deg_s'}`. Then match rows on all of those columns together, not just `session_id`.

**Particular clusters:**
```matlab
selection = struct('areas', {{'VISp'}}, 'unit_ids', [951011262 951011300]);
result = mean_response(cache_folder, selection, {'unit_id', 'Speed_deg_s'}, struct('average_over', 'trials'));   % each unit's PSTH
plot_mean_response(result, 'Speed_deg_s', 'unit_id');
```
To list a session's clusters, look at `loaded.A_VISp.units.unit_id` in its cache file (see below), or run with `group_by` set to `{'unit_id'}`.

**Cell types:**
```matlab
selection = struct('areas', {{'VISp'}}, 'unit_filter', @(units) units.is_rs);              % RS units only
result = mean_response(cache_folder, struct('areas', {{'VISp'}}), {'is_rs'}, struct('average_over', 'units'));   % RS vs FS
selection = struct('areas', {{'VISp'}}, 'unit_filter', @(units) units.v1_depth_norm < 0.4); % superficial V1
```

**One curve per session (to see the animals one by one):**
```matlab
result = mean_response(cache_folder, struct('areas', {{'VISp'}}, 'states', 2), {'session_id'});
```

**Summed rate in spikes/s instead of normalised units:**
```matlab
result = mean_response(cache_folder, struct('areas', {{'VISp'}}), {'Speed_deg_s'}, struct('signal', 'MUA'));
```

**Fitting a model** (section 9 of the examples has a full speed-tuning fit):
```matlab
result = mean_response(cache_folder, struct('areas', {{'VISp'}}, 'states', 2), {'Speed_deg_s'}, struct('response_window', [0 1]));
speeds = result.curves.Speed_deg_s;  responses = result.curves.window_mean;  response_sems = result.curves.window_sem;
% or fit each session separately: result.sample_curves{k} has one row per session for speeds(k)
```

## Reading the files directly

**A cache file** holds one variable `info` and one variable per area, `A_<area>`. These names are the cache's file format (the released zip uses them), so they stay short:

```matlab
cache_file = fullfile(cache_folder, 'session_779839471.mat');
whos('-file', cache_file)                         % info, A_VISp, A_LGd
loaded = load(cache_file, 'info', 'A_VISp');      % load only what you need
```

| Variable | Contents |
|---|---|
| `info.Trials` | one row per trial: `onset`, `duration`, stimulus values, `condition`, `block`, `state`, `mean_speed_cm_s`, ... |
| `info.Conditions` | one row per condition (combination of stimulus values), with `n_trials` |
| `info.TrialsStim`, `info.TrialID` | condition and state of each trial (the agreed format) |
| `info.t` | centre of each time bin, s from stimulus onset |
| `info.session_id`, `subject_id`, `genotype`, `sex`, `age_in_days` | which session and animal |
| `info.opt`, `info.opt_requested` | the options used |
| `A_VISp.SingleCell` | trials × time × units, each unit normalised (soft-norm) |
| `A_VISp.MUA` | trials × time, summed over units, spikes/s |
| `A_VISp.units` | one row per unit, i.e. per page of `SingleCell` (all `S.units` columns) |

These names (`Trials`, `SingleCell`, `t`, ...) come from `trial_block.m`, which this code doesn't change.

For example, the V1 population at 64 deg/s while stationary:

```matlab
trials = loaded.info.Trials;
is_chosen_trial = trials.Speed_deg_s == 64 & trials.state == 2;
unit_means = mean(loaded.A_VISp.SingleCell(is_chosen_trial, :, :), 1, 'omitnan');   % mean over trials
population_mean = mean(unit_means, 3, 'omitnan');                                  % then over units
plot(loaded.info.t, population_mean)
```

**A raw session file** (on the server; [`allen_fc/README.md`](../README.md) documents every variable):

```matlab
S = load(fullfile(data_dir, 'session_779839471.mat'));
units = struct2table(S.units);           % one row per unit
spike_times = S.spike_times{5};          % spike times (s) of the unit in row 5
```

## Notes

- **Normalisation.** `SingleCell` is normalised per session over all of that session's trials, before any selection. So selecting trials doesn't change a unit's scale.
- **NaN trials.** Trials that overlap an Allen invalid span are NaN for the affected units, and are left out of the means.
- **Few trials.** `min_trials` (default 5) applies per session and per curve. A session with too few trials in a group is left out of that curve only, so `n_samples` can differ between curves. Running trials are scarce in some mice.
- **Sessions vs animals.** Each animal has one session in this dataset, so `'sessions'` and `'subjects'` give the same answer.
- **Pooled areas.** With `pool_areas = true`, a session's curve is the mean over all its selected units, whatever the area. With `signal = 'MUA'` it is the mean of the areas' summed rates.
- **Text ids.** `subject_id` is stored as text in the raw files; `mean_response` turns it into a number.
- **Names changed in this version.** For older scripts: `cache_blocks` → `cache_trial_blocks`.
  - `sel` fields: `state` → `states`, `genotype` → `genotypes`, `params` → `trial_values`, `trials` → `trial_filter`, `units` → `unit_filter`.
  - `opt` fields: `level` → `average_over`, `resp_window` → `response_window`.
  - Output: `R.t` → `result.time`, `curve`/`sem` → `response_mean`/`response_sem`, `n` → `n_samples`, `resp`/`resp_sem` → `window_mean`/`window_sem`, `samples` → `sample_curves`. `R.rows` was removed.
