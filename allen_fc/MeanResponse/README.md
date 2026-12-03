# Mean response curves: `mean_response` and its cache

This code collects responses across sessions (animals), areas, units (clusters) and trials, for any selection you make, and returns a mean curve with its SEM for each group. The curves, and the per-session (or per-unit, per-trial, per-animal) curves behind them, are ready to fit models to.

It builds on the agreed format from `trial_block.m` (in `allen_fc/helpers/`; see [`allen_fc/README.md`](../README.md)) and changes none of the existing scripts.

**No access to the server?** Download the ready-made cache, [`allen_fc_cache_dot_motion_VISp_LGd.zip`](https://github.com/SaleemLab/JosephThomas_PhD/releases/download/cache-dot_motion-VISp-LGd-v1/allen_fc_cache_dot_motion_VISp_LGd.zip), from the [release `cache-dot_motion-VISp-LGd-v1`](https://github.com/SaleemLab/JosephThomas_PhD/releases/tag/cache-dot_motion-VISp-LGd-v1), or run `download_cache()` in MATLAB ([details below](#working-without-the-server-the-release-cache)).

Everything is in this folder, `allen_fc/MeanResponse/`:

| File | What it does |
|---|---|
| `mean_response_examples.m` | **Start here.** One section per type of query, to run one section at a time |
| `cache_blocks.m` | runs `trial_block` on every session once and saves the result locally |
| `mean_response.m` | selects, splits and averages, then returns the mean curves |
| `plot_mean_response.m` | plots the output of `mean_response`, mean ± SEM |
| `download_cache.m` | downloads the ready-made cache from the GitHub release, for working without the server |

The code needs this folder and `allen_fc/helpers/` (for `trial_block` and the functions it uses) on the MATLAB path. The examples script adds both itself.

## How it works

**Step 1: cache.** Loading a raw session file takes 10–60 s, and there are 26 of them (14 GB). `cache_blocks` loads each session once and runs `trial_block` on it, which bins, smooths and normalises the spikes. It then saves the result as a small local file. Every query after that reads only these files, which takes seconds.

**Step 2: query.** `mean_response(src, sel, group_by, opt)` goes through the cached sessions. You tell it four things:

- **`sel`**: what goes in (sessions, animals, genotypes, areas, units, trials)
- **`group_by`**: how to split it, with one curve per combination (e.g. speed × state)
- **`opt.level`**: what one sample is (trials, units, sessions or animals), which sets what the mean and SEM are taken over
- **`opt`**: everything else (MUA or single cells, minimum trials, response window)

## Where things are

| | |
|---|---|
| `Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph\` | the raw session files. **Read only:** nothing in this code writes there |
| `Documents\MATLAB\allen_fc_cache\<stimulus>\session_<id>.mat` | the cache (`fullfile(userpath, 'allen_fc_cache')`), local and outside the repo |
| GitHub release `cache-dot_motion-VISp-LGd-v1` | the same cache as a zip, for anyone without the server (next section) |

The cache now holds `dot_motion` for **VISp and LGd** in all 24 standard sessions (173 MB). The two sessions with nonstandard dot motion (766640955, 767871931) have no `dot_motion` and are skipped.

V1 has units in 22 sessions (1,597 units). LGd has units in only 11 (334 units), and three of those have very few (2, 6 and 9 units). Sessions with no units in an area simply don't contribute to it.

## Working without the server: the release cache

You don't need `Z:` to analyse the data. `mean_response` reads only the cache, and a ready-made cache is attached to the repository's GitHub release [**`cache-dot_motion-VISp-LGd-v1`**](https://github.com/SaleemLab/JosephThomas_PhD/releases/tag/cache-dot_motion-VISp-LGd-v1):

| | |
|---|---|
| File | `allen_fc_cache_dot_motion_VISp_LGd.zip` (172 MB) |
| Contents | `dot_motion/session_<id>.mat` for the 24 standard sessions, VISp and LGd, plus `CACHE_INFO.txt` listing the settings and units per session |
| Settings | those in `mean_response_examples.m`: window −0.2 to 1.8 s, 10 ms bins, 20 ms Gaussian smoothing, soft-norm (c = 5), state judged over 0–1 s, QC-pass units |

**Getting it from MATLAB.** This downloads the zip, unpacks it into `Documents\MATLAB\allen_fc_cache` and deletes the zip:

```matlab
addpath(here);                              % here = the allen_fc\MeanResponse folder
addpath(fullfile(here, '..', 'helpers'));   % allen_fc\helpers
src = download_cache();                     % returns fullfile(userpath, 'allen_fc_cache', 'dot_motion')
R = mean_response(src, struct('areas', {{'VISp'}}, 'state', 2), {'Speed_deg_s'});
```

It does nothing if the cache is already there. Use `download_cache('D:\somewhere')` for another folder, or `download_cache([], struct('force', true))` to download it again.

**Getting it from the browser.** [Download the zip](https://github.com/SaleemLab/JosephThomas_PhD/releases/download/cache-dot_motion-VISp-LGd-v1/allen_fc_cache_dot_motion_VISp_LGd.zip) (or open the repository's **Releases** page → `cache-dot_motion-VISp-LGd-v1`), and either unzip it into your cache folder yourself or let MATLAB do it:

```matlab
src = download_cache([], struct('zip_file', 'C:\Users\me\Downloads\allen_fc_cache_dot_motion_VISp_LGd.zip'));
```

After that, use `src` in every recipe below. Skip section 1 of `mean_response_examples.m` and run the others as they are; `cache_dir` there is the same default folder.

**What you can't do without the raw files.** You can't add an area (e.g. LP), a stimulus (e.g. gratings) or different settings. Those need `cache_blocks` and the `session_<id>.mat` files. If you get the raw files later, `cache_blocks` recognises the downloaded files (same settings, same areas) and skips them.

**Making a new release** (for whoever has the server). Build the cache with `cache_blocks`, then zip `dot_motion\` and `CACHE_INFO.txt` from the cache folder. Create a GitHub release with a new tag (e.g. `cache-dot_motion-VISp-LGd-LP-v2`) and attach the zip. Then pass the new names to `download_cache` with `struct('tag', ..., 'asset', ...)`, or change its defaults. The repository is public, so anyone can download the release.

## Setting up

```matlab
here = fileparts(mfilename('fullpath'));          % or the path to allen_fc\MeanResponse
addpath(here);                                    % cache_blocks, mean_response, plot_mean_response, download_cache
addpath(fullfile(here, '..', 'helpers'));         % allen_fc\helpers: trial_block and the functions it uses
data_dir  = 'Z:\ibn-vision\DATA\ExternalDatasets\ABI_VisualCoding_Neuropixels\exports_for_joseph';
cache_dir = fullfile(userpath, 'allen_fc_cache');
src = fullfile(cache_dir, 'dot_motion');          % the folder mean_response reads
```

To add areas or another stimulus, run `cache_blocks` again:

```matlab
opt = struct('window', [-0.2 1.8], 'bin_s', 0.01, 'smooth_method', 'gaussian', 'smooth_s', 0.02, ...
             'cell_norm', 'softnorm', 'softnorm_c', 5, 'state_window', [0 1], 'qc_only', true);
cache_blocks(data_dir, cache_dir, 'dot_motion', {'VISp', 'LGd', 'VISl', 'LP'}, opt);   % more areas
cache_blocks(data_dir, cache_dir, 'drifting_gratings_75_repeats', {'VISp', 'LGd'}, opt);  % another stimulus
cache_blocks(data_dir, cache_dir, 'dot_motion', {'VISp'}, opt, [779839471 781842082]);   % two sessions only
```

The cache remembers the settings it was made with. If you call it again with the same `opt` and areas, it skips the session. If `opt` changes or an area is missing, it rebuilds that session, keeping only the areas you asked for this time. So list every area you want in one call.

For gratings, use a window that covers the 2 s stimulus, e.g. `opt.window = [-0.5 2.5]` and `opt.state_window = [0 2]`. Different settings for the same stimulus need their own `cache_dir`, because all the sessions in one folder must share one time axis.

## Making a selection: `sel`

Every field is optional. Leaving a field out means "everything".

| Field | Example | Keeps |
|---|---|---|
| `areas` | `{'VISp', 'LGd'}` | these areas, each with its own curves (default `{'VISp'}`) |
| `sessions` | `[779839471 781842082]` | these sessions |
| `subjects` | `[760960650]` | these animals (`S.meta.subject_id`) |
| `genotype` | `{'Sst'}`, `{'Pvalb', 'Vip'}`, `{'wt/wt'}` | sessions whose genotype contains any of these strings |
| `state` | `2`, `[1 2]` | 1 = running, 2 = stationary, 0 = neither |
| `params` | `struct('Speed_deg_s', 64, 'Dir', [0 45])` | trials with these stimulus values (any trial column) |
| `trials` | `@(tr) tr.mean_speed_cm_s > 10` | trials for which your own rule is true |
| `unit_ids` | `[951011262 951011300]` | these clusters (`unit_id` is unique across the dataset) |
| `units` | `@(u) u.is_rs & u.snr > 2` | units for which your own rule is true (any `units` column) |

Trial columns available for `dot_motion`: `onset`, `duration`, `Dir`, `Speed`, `Speed_deg_s`, `condition`, `block`, `state`, `mean_speed_cm_s`, `frac_running`, `frac_still`. Unit columns: everything in `S.units` (see [`allen_fc/README.md`](../README.md)), e.g. `is_rs`, `probe`, `firing_rate`, `snr`, `v1_depth_norm`.

`sel` is a struct, and a cell array inside `struct(...)` needs double braces: `struct('areas', {{'VISp'}})`. Alternatively, build it field by field: `sel = struct(); sel.areas = {'VISp'};`.

## Splitting: `group_by`

A cell array of names. You get one curve per combination of their values. Each name can be:

- **a trial column**: `'Speed_deg_s'`, `'Dir'`, `'state'`, `'condition'`, and for gratings `'orientation'` or `'contrast'`
- **a unit column**: `'is_rs'` (RS vs FS), `'probe'`, or `'unit_id'` (one curve per cluster)
- **a session field**: `'session_id'` (one curve per session), `'subject_id'`, `'genotype'`, `'area'`

`{}` gives one curve per area from everything selected. Areas are always kept apart unless `opt.pool_areas = true`.

## What the mean is over: `opt.level`

| `level` | One sample is | Use it for |
|---|---|---|
| `'sessions'` (default) | a session's population curve (mean of its units) | the usual across-animal mean ± SEM |
| `'subjects'` | an animal's curve (mean of its sessions) | the same here, since each animal has one session |
| `'units'` | one unit's trial-averaged curve | every unit counts once, SEM over units |
| `'trials'` | one trial's population curve | pooled trials, SEM over trials; one unit's own PSTH |

## Other options: `opt`

| Field | Default | Meaning |
|---|---|---|
| `signal` | `'SingleCell'` | units as normalised by `trial_block` (soft-norm), averaged so each counts equally. `'MUA'` = the area's summed rate in spikes/s; unit selections don't apply to it |
| `min_trials` | `5` | a session contributes to a curve only with at least this many trials |
| `resp_window` | `[]` | e.g. `[0 1]`: also return `resp`, the mean over that window, with `resp_sem`. Good for tuning curves |
| `pool_areas` | `false` | put the units of all selected areas together |
| `verbose` | `true` | print each session used |

## What comes back: `R`

| Field | Contents |
|---|---|
| `R.t` | time of each bin, s from onset |
| `R.curves` | table, one row per curve: the group values, `curve` (mean, 1 × T), `sem`, `n` (samples), `n_sessions`, `n_subjects`, `n_units`, `n_trials`, and `resp` / `resp_sem` if `resp_window` was set |
| `R.samples{g}` | the sample curves behind row `g` of `R.curves` (n × T), e.g. one per session |
| `R.sample_info{g}` | which session / animal / unit each of those samples is |
| `R.session_ids` | sessions that contributed to at least one curve |
| `R.rows` | the per-session (or per-unit, per-trial) pieces everything was built from |

Each row's values can be used directly: `R.curves.curve(R.curves.state == 2, :)` gives the stationary curves.

`plot_mean_response(R, colour_by, panel_by)` draws them, e.g. `plot_mean_response(R, 'state', 'Speed_deg_s')` for colour by state with one panel per speed.

## Recipes

All of these assume the setup above.

**All animals, V1, one curve per speed and state:**
```matlab
sel = struct('areas', {{'VISp'}}, 'state', [1 2]);
R = mean_response(src, sel, {'Speed_deg_s', 'state'}, struct('resp_window', [0 1]));
plot_mean_response(R, 'state', 'Speed_deg_s');
```

**A subset of speeds, stationary only:**
```matlab
sel = struct('areas', {{'VISp'}}, 'state', 2, 'params', struct('Speed_deg_s', [16 64 256]));
R = mean_response(src, sel, {'Speed_deg_s'});
```

**A subset of sessions, or of animals, or of genotypes:**
```matlab
sel = struct('areas', {{'VISp'}}, 'sessions', [779839471 781842082 768515987]);
sel = struct('areas', {{'VISp'}}, 'subjects', [760960650]);
sel = struct('areas', {{'VISp'}}, 'genotype', {{'Sst'}});
```

**A random 80% of the sessions:**
```matlab
sel = struct('areas', {{'VISp'}}, 'params', struct('Speed_deg_s', 64));
Rall = mean_response(src, sel);                       % first, every session that contributes
pick = Rall.session_ids(randperm(numel(Rall.session_ids), round(0.8 * numel(Rall.session_ids))));
sel.sessions = pick;
R = mean_response(src, sel);
```
For many draws (bootstrap), take random rows of `Rall.samples{1}` (one row per session) instead of calling `mean_response` again (section 7 of the examples).

**Several areas side by side:**
```matlab
sel = struct('areas', {{'VISp', 'LGd'}}, 'state', 2);
R = mean_response(src, sel, {'Speed_deg_s'});
plot_mean_response(R, 'area', 'Speed_deg_s');
```

**Paired recordings: LGd and V1 from the same sessions:**
```matlab
sel = struct('areas', {{'VISp', 'LGd'}}, 'state', 2, 'params', struct('Speed_deg_s', 64));
R = mean_response(src, sel, {'session_id'}, struct('resp_window', [0 1]));
v1  = R.curves(strcmp(R.curves.area, 'VISp'), :);
lgd = R.curves(strcmp(R.curves.area, 'LGd'), :);
[paired, iv, il] = intersect(v1.session_id, lgd.session_id);   % sessions with both
V1 = v1.curve(iv, :);  LGd = lgd.curve(il, :);                 % row j = the same session in both
```
At 64 deg/s, stationary, this gives 7 pairs. Two more sessions have both areas but fewer than 5 such trials. Use `lgd.n_units(il)` to drop pairs with very few LGd units. For several speeds or states at once, put them in `group_by`, e.g. `{'session_id', 'Speed_deg_s'}`, and match rows on all of those columns together, not just `session_id`.

**Particular clusters:**
```matlab
sel = struct('areas', {{'VISp'}}, 'unit_ids', [951011262 951011300]);
R = mean_response(src, sel, {'unit_id', 'Speed_deg_s'}, struct('level', 'trials'));   % each unit's PSTH
plot_mean_response(R, 'Speed_deg_s', 'unit_id');
```
To list the clusters of a session, look at `L.A_VISp.units.unit_id` in its cache file (see below), or run with `group_by` `{'unit_id'}`.

**Cell types:**
```matlab
sel = struct('areas', {{'VISp'}}, 'units', @(u) u.is_rs);                % RS units only
R = mean_response(src, struct('areas', {{'VISp'}}), {'is_rs'}, struct('level', 'units'));   % RS vs FS
sel = struct('areas', {{'VISp'}}, 'units', @(u) u.v1_depth_norm < 0.4);  % superficial V1
```

**One curve per session (to see the animals one by one):**
```matlab
R = mean_response(src, struct('areas', {{'VISp'}}, 'state', 2), {'session_id'});
```

**Summed rate in spikes/s instead of normalised units:**
```matlab
R = mean_response(src, struct('areas', {{'VISp'}}), {'Speed_deg_s'}, struct('signal', 'MUA'));
```

**Fitting a model** (section 9 of the examples has a full speed-tuning fit):
```matlab
R = mean_response(src, struct('areas', {{'VISp'}}, 'state', 2), {'Speed_deg_s'}, struct('resp_window', [0 1]));
x = R.curves.Speed_deg_s;    y = R.curves.resp;    e = R.curves.resp_sem;   % a tuning curve
% or fit each session separately: R.samples{g} has one row per session for speed x(g)
```

## Reading the files directly

**A cache file** holds one variable `info` and one variable per area, `A_<area>`:

```matlab
f = fullfile(src, 'session_779839471.mat');
whos('-file', f)                         % info, A_VISp, A_LGd
L = load(f, 'info', 'A_VISp');           % load only what you need
```

| Variable | Contents |
|---|---|
| `info.Trials` | one row per trial: `onset`, `duration`, stimulus parameters, `condition`, `block`, `state`, `mean_speed_cm_s`, ... |
| `info.Conditions` | one row per condition (combination of parameters), with `n_trials` |
| `info.TrialsStim`, `info.TrialID` | condition and state of each trial (the agreed format) |
| `info.t` | time of each bin, s from onset |
| `info.session_id`, `subject_id`, `genotype`, `sex`, `age_in_days` | which session and animal |
| `info.opt`, `info.opt_requested` | the settings used |
| `A_VISp.SingleCell` | trials × time × units, each unit normalised (soft-norm) |
| `A_VISp.MUA` | trials × time, summed over units, spikes/s |
| `A_VISp.units` | one row per unit, i.e. per page of `SingleCell` (all `S.units` columns) |

For example, the V1 population at 64 deg/s while stationary:

```matlab
tr = L.info.Trials;
use = tr.Speed_deg_s == 64 & tr.state == 2;
pop = mean(mean(L.A_VISp.SingleCell(use, :, :), 1, 'omitnan'), 3, 'omitnan');   % trials, then units
plot(L.info.t, pop)
```

**A raw session file** (on the server; [`allen_fc/README.md`](../README.md) documents every variable):

```matlab
S = load(fullfile(data_dir, 'session_779839471.mat'));
units = struct2table(S.units);           % one row per unit
st = S.spike_times{5};                   % spike times (s) of the unit in row 5
```

## Notes

- **Normalisation.** `SingleCell` is normalised per session over all of that session's trials, before any selection. Selecting trials therefore doesn't change a unit's scale.
- **NaN trials.** Trials that overlap an Allen invalid span are NaN for the affected units. They are left out of the means.
- **Few trials.** `min_trials` (default 5) applies per session and per curve. A session with too few trials in a group is left out of that curve only, so `n` can differ between curves. Running trials are scarce in some mice.
- **Sessions vs animals.** Each animal has one session in this dataset, so `'sessions'` and `'subjects'` give the same answer.
- **Text ids.** `subject_id` is stored as text in the raw files; `mean_response` turns it into a number.
