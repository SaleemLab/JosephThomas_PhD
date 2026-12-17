function result = mean_response(data_source, selection, group_by, options)
%MEAN_RESPONSE  Mean response curves (mean +- SEM) for any selection of sessions, areas, units and trials.
%
%   result = mean_response(cache_folder, selection, group_by, options)
%   result = mean_response({block_1, block_2}, selection, group_by, options)   blocks from trial_block.m
%
%   Example: V1 of every animal, one curve per dot speed and behavioural state, mean +- SEM over sessions
%     selection = struct('areas', {{'VISp'}});
%     result = mean_response(cache_folder, selection, {'Speed_deg_s', 'state'});
%     plot_mean_response(result, 'state', 'Speed_deg_s');
%
% ---- data_source -------------------------------------------------------------------------------------
%   Either a folder made by cache_trial_blocks.m (cache_dir/<stimulus_name>), read one session at a time,
%   or a cell array of blocks returned by trial_block.m that are already in memory.
%
% ---- selection: WHAT goes in (every field is optional; a missing field means "everything") -----------
%   areas         {'VISp'}   cell array of area names. Each area gets its own curves unless pool_areas
%   sessions      []         session ids to use
%   subjects      []         subject (animal) ids to use
%   genotypes     {}         keep sessions whose genotype contains any of these texts, e.g. {'Sst', 'Pvalb'}
%   states        []         behavioural states to keep: 1 = running, 2 = stationary, 0 = neither
%   trial_values  struct()   trial column -> allowed values, e.g. struct('Speed_deg_s', [64 128], 'Dir', 0)
%   trial_filter  []         your own rule on the trials table, returning true/false per trial,
%                            e.g. @(trials) trials.mean_speed_cm_s > 10
%   unit_ids      []         particular units (clusters), by their Allen unit_id (unique across the dataset)
%   unit_filter   []         your own rule on the units table, returning true/false per unit,
%                            e.g. @(units) units.is_rs & units.snr > 2
%
% ---- group_by: HOW the selection is split (one curve per combination of values) ----------------------
%   A cell array of names. Each name is one of
%     a trial column     e.g. 'Speed_deg_s', 'Dir', 'state', 'condition', 'orientation', 'contrast'
%     a units column     e.g. 'is_rs', 'probe', 'unit_id' (one curve per unit)
%     a session field    'session_id', 'subject_id', 'genotype', 'area'
%   {} gives one curve per area from everything selected.
%
% ---- options -------------------------------------------------------------------------------------------
%   signal          'SingleCell'  'SingleCell' = each unit normalised by trial_block, so every unit counts
%                                 equally. 'MUA' = the area's summed rate in spikes/s; it is one signal per
%                                 area, so unit selections and unit columns in group_by do not apply to it
%   average_over    'sessions'    what one sample is, i.e. what the mean and SEM are taken over:
%                                   'trials'    one trial's population curve (mean over the selected units)
%                                   'units'     one unit's curve (mean over the selected trials)
%                                   'sessions'  one session's curve (mean over its unit curves)
%                                   'subjects'  one animal's curve (mean over its session curves)
%   min_trials      5             a session adds to a curve only if it has at least this many trials in it
%   response_window []            e.g. [0 1]: also give one number per curve, the mean over these times
%                                 (s from stimulus onset), with its SEM. Useful for tuning curves
%   pool_areas      false         true = put the units of all selected areas together in one curve
%   verbose         true          print a line for every session used
%
% ---- result ----------------------------------------------------------------------------------------------
%   result.time            1 x n_time, centre of each time bin (s from stimulus onset)
%   result.curves          table, one row per curve: the group_by values (and area), then
%                            response_mean   1 x n_time   mean over samples
%                            response_sem    1 x n_time   standard error of the mean over samples
%                            n_samples, n_sessions, n_subjects, n_units, n_trials
%                            window_mean, window_sem      only if response_window was given
%   result.sample_curves   cell, one entry per row of result.curves: n_samples x n_time, the curves the
%                          mean was taken over (e.g. one row per session). Fit models to these
%   result.sample_info     cell, one entry per row of result.curves: a table saying which session /
%                          subject / unit each row of sample_curves is
%   result.session_ids     the sessions that added to at least one curve
%   result.selection, result.group_by, result.options   the inputs, with every default filled in
%
% HOW IT WORKS
%   Stage 1 goes through the sessions one at a time. In each selected area it keeps the selected trials
%   and units, splits the trials by the trial columns of group_by and the units by the unit columns, and
%   stores one row per unit (each unit's mean over the trials) or, for average_over 'trials', one row per
%   trial (the mean over the units).
%   Stage 2 puts the rows of all sessions in one table and splits it by every group_by name (plus area).
%   For each curve it turns the rows into samples (units or trials as they are; sessions = mean of the
%   session's units; subjects = mean of the subject's sessions) and takes the mean and SEM over them.

% =========================================================================================================
% 0. Inputs and defaults
% =========================================================================================================
if nargin < 2 || isempty(selection)
    selection = struct();                                   % no selection given: use everything
end
if nargin < 3
    group_by = {};                                          % no grouping given: one curve per area
end
if nargin < 4
    options = struct();                                     % no options given: use all the defaults
end
if ischar(group_by)
    group_by = {group_by};                                  % allow a single name, e.g. 'state'
end

% the default value of every selection field; apply_defaults replaces those the caller gave
default_selection = struct( ...
    'areas', {{'VISp'}}, ...
    'sessions', [], ...
    'subjects', [], ...
    'genotypes', {{}}, ...
    'states', [], ...
    'trial_values', struct(), ...
    'trial_filter', [], ...
    'unit_ids', [], ...
    'unit_filter', []);
selection = apply_defaults(default_selection, selection);   % stops with an error on a misspelt field
selection.areas = cellstr(selection.areas);                 % allow 'VISp' as well as {'VISp'}
selection.genotypes = cellstr(selection.genotypes);         % allow 'Sst' as well as {'Sst'}

% the default value of every option, filled in the same way
default_options = struct( ...
    'signal', 'SingleCell', ...
    'average_over', 'sessions', ...
    'min_trials', 5, ...
    'response_window', [], ...
    'pool_areas', false, ...
    'verbose', true);
options = apply_defaults(default_options, options);
% check the text options against their allowed values (this also completes short forms, e.g. 'sess')
options.signal = validatestring(options.signal, {'SingleCell', 'MUA'});
options.average_over = validatestring(options.average_over, {'trials', 'units', 'sessions', 'subjects'});

use_mua = strcmp(options.signal, 'MUA');                    % true when the summed rate is used
% MUA is one summed signal per area, so it cannot be split up or filtered by unit
if use_mua && (~isempty(selection.unit_ids) || ~isempty(selection.unit_filter) ...
        || strcmp(options.average_over, 'units'))
    error(['mean_response: MUA is summed over all the units of an area, so unit selections and ' ...
        'average_over ''units'' do not apply to it. Use signal ''SingleCell'' instead.']);
end

% group_by names that describe a whole session rather than a trial or a unit
session_fields = {'session_id', 'subject_id', 'genotype', 'area'};

% =========================================================================================================
% 1. The list of sessions to read
% =========================================================================================================
if ischar(data_source) || isstring(data_source)            % a cache folder
    session_files = dir(fullfile(data_source, 'session_*.mat'));   % one file per cached session
    if isempty(session_files)
        error('mean_response: no session_*.mat files in %s. Run cache_trial_blocks first.', data_source);
    end
    session_list = fullfile({session_files.folder}, {session_files.name});   % full path of each file
    if ~isempty(selection.sessions)
        % read the session id from each file name and skip unwanted sessions before loading anything
        file_session_ids = cellfun(@(name) sscanf(name, 'session_%d.mat'), {session_files.name});
        session_list = session_list(ismember(file_session_ids, selection.sessions));
    end
else                                                        % blocks that are already in memory
    session_list = data_source;
    if isstruct(session_list)
        session_list = num2cell(session_list);              % a struct array becomes a cell array
    end
end

% =========================================================================================================
% 2. Stage 1: go through the sessions and make one row per unit (or per trial)
% =========================================================================================================
row_tables = {};                                            % one table of rows per piece, joined at the end
time = [];                                                  % the time axis, taken from the first session
session_ids = [];                                           % the sessions that gave at least one row
piece_number = 0;                                           % counts the pieces (session x area x trial
                                                            % group x unit group), used later to count
                                                            % units and trials without counting any twice
for session_index = 1:numel(session_list)
    % the session information (trials, time axis, ids) and the name of where its areas are
    session_info = read_session_info(session_list{session_index});

    % ---- session-level selection: skip the whole session if it is not wanted
    if ~isempty(selection.sessions) && ~ismember(session_info.session_id, selection.sessions)
        continue
    end
    if ~isempty(selection.subjects) && ~ismember(session_info.subject_id, selection.subjects)
        continue
    end
    if ~isempty(selection.genotypes) && ~any(contains(session_info.genotype, selection.genotypes, 'IgnoreCase', true))
        continue                                            % the genotype contains none of the texts asked for
    end

    % ---- every session must have the same time axis, or their curves could not be averaged
    if isempty(time)
        time = session_info.t;                              % the first session sets the time axis
    elseif ~isequal(size(session_info.t), size(time)) || max(abs(session_info.t - time)) > 1e-9
        error('mean_response: session %d has a different time axis; cache all sessions with the same options.', ...
            session_info.session_id);
    end

    % ---- trial selection: true for each trial that is kept (the same for every area of this session)
    trials = session_info.Trials;                           % one row per trial: onset, stimulus, state, speed
    trial_is_selected = true(height(trials), 1);            % start with every trial
    if ~isempty(selection.states)
        trial_is_selected = trial_is_selected & ismember(trials.state, selection.states);
    end
    trial_columns_asked = fieldnames(selection.trial_values);   % e.g. {'Speed_deg_s'; 'Dir'}
    for column_index = 1:numel(trial_columns_asked)
        column_name = trial_columns_asked{column_index};
        if ~ismember(column_name, trials.Properties.VariableNames)
            error('mean_response: session %d has no trial column %s.', session_info.session_id, column_name);
        end
        allowed_values = selection.trial_values.(column_name);
        trial_is_selected = trial_is_selected & ismember(trials.(column_name), allowed_values);
    end
    if ~isempty(selection.trial_filter)
        trial_is_selected = trial_is_selected & logical(selection.trial_filter(trials));   % the caller's rule
    end

    session_was_used = false;                               % becomes true once this session gives a row
    for area_index = 1:numel(selection.areas)
        area_name = selection.areas{area_index};
        area_data = read_area(session_list{session_index}, area_name);   % MUA, SingleCell and units
        units = area_data.units;                            % one row per unit of this area

        % which group_by names are trial columns and which are unit columns
        [trial_group_columns, unit_group_columns] = sort_group_by_names(group_by, trials, units, ...
            session_fields, session_info.session_id);
        if use_mua && ~isempty(unit_group_columns)
            error('mean_response: group_by %s is a units column, which does not apply to MUA.', ...
                strjoin(unit_group_columns, ', '));
        end

        % ---- the responses to average (trials x time x units) and the units they belong to
        if use_mua
            if isempty(units)
                continue                                    % no units in this area: its MUA is empty, skip it
            end
            responses = area_data.MUA;                      % trials x time: treated as one single "unit"
            n_units_summed = height(units);                 % the MUA is the sum over this many units
            unit_table = units(1, {});                      % one "unit" with no columns to group by
            unit_ids = NaN;                                 % it is not a real unit
        else
            unit_is_selected = true(height(units), 1);      % start with every unit of the area
            if ~isempty(selection.unit_ids)
                unit_is_selected = unit_is_selected & ismember(units.unit_id, selection.unit_ids);
            end
            if ~isempty(selection.unit_filter) && ~isempty(units)
                unit_is_selected = unit_is_selected & logical(selection.unit_filter(units));   % caller's rule
            end
            if ~any(unit_is_selected)
                continue                                    % no unit left in this area: skip it
            end
            responses = area_data.SingleCell(:, :, unit_is_selected);   % trials x time x selected units
            unit_table = units(unit_is_selected, :);        % the matching rows of the units table
            unit_ids = unit_table.unit_id;                  % their Allen unit ids
        end

        % ---- split the units into groups by the unit columns of group_by (one group if there are none)
        [unit_group_of_unit, unit_group_values] = find_groups(unit_table, unit_group_columns);

        % ---- split the selected trials into groups by the trial columns of group_by. Trials with a
        %      missing value (NaN) in one of those columns get group NaN and are left out
        selected_trials = find(trial_is_selected);
        [trial_group_of_trial, trial_group_values] = find_groups(trials(selected_trials, :), trial_group_columns);

        % ---- one piece per (trial group, unit group)
        for trial_group = 1:height(trial_group_values)
            trials_in_group = selected_trials(trial_group_of_trial == trial_group);
            if numel(trials_in_group) < options.min_trials
                continue                                    % too few trials: this session gives nothing here
            end
            for unit_group = 1:height(unit_group_values)
                units_in_group = find(unit_group_of_unit == unit_group);
                piece_responses = responses(trials_in_group, :, units_in_group);   % trials x time x units

                if strcmp(options.average_over, 'trials')
                    % one row per trial: the mean over the units of the piece
                    piece_curves = mean(piece_responses, 3, 'omitnan');            % trials x time
                    piece_unit_ids = nan(numel(trials_in_group), 1);               % rows are not single units
                else
                    % one row per unit: the mean over the trials of the piece. permute turns the
                    % 1 x time x units result into units x time
                    piece_curves = permute(mean(piece_responses, 1, 'omitnan'), [3 2 1]);
                    piece_unit_ids = unit_ids(units_in_group);
                end
                n_rows = size(piece_curves, 1);
                piece_number = piece_number + 1;

                % the rows of this piece: session information, then the group values, then the curves
                piece_table = table( ...
                    repmat(session_info.session_id, n_rows, 1), ...
                    repmat(session_info.subject_id, n_rows, 1), ...
                    repmat({session_info.genotype}, n_rows, 1), ...
                    repmat({area_name}, n_rows, 1), ...
                    'VariableNames', {'session_id', 'subject_id', 'genotype', 'area'});
                % add the values of this trial group and unit group (e.g. Speed_deg_s 64, is_rs true)
                piece_table = [piece_table, ...
                    repmat(trial_group_values(trial_group, :), n_rows, 1), ...
                    repmat(unit_group_values(unit_group, :), n_rows, 1)];
                if ~ismember('unit_id', unit_group_columns)
                    piece_table.unit_id = piece_unit_ids;   % which unit each row is (NaN for trial rows)
                end
                piece_table.piece_number = repmat(piece_number, n_rows, 1);
                piece_table.n_trials_in_piece = repmat(numel(trials_in_group), n_rows, 1);
                if use_mua
                    piece_table.n_units_in_piece = repmat(n_units_summed, n_rows, 1);
                else
                    piece_table.n_units_in_piece = repmat(numel(units_in_group), n_rows, 1);
                end
                piece_table.curve = double(piece_curves);   % the curves themselves, n_rows x n_time
                row_tables{end + 1} = piece_table; %#ok<AGROW>
                session_was_used = true;
            end
        end
    end

    if session_was_used
        session_ids(end + 1) = session_info.session_id; %#ok<AGROW>
        if options.verbose
            fprintf('mean_response: session %d used\n', session_info.session_id);
        end
    end
end
if isempty(row_tables)
    error('mean_response: nothing matched the selection (check areas, sessions, trial_values and min_trials).');
end
all_rows = vertcat(row_tables{:});                          % the rows of every session in one table

% =========================================================================================================
% 3. Stage 2: one curve per combination of the group_by values
% =========================================================================================================
curve_columns = group_by;                                   % the columns that define one curve
if ~options.pool_areas && ~ismember('area', curve_columns)
    curve_columns = [{'area'}, curve_columns];              % keep the areas apart, unless pooled
end
% curve_of_row says which curve each row belongs to; curves starts as one row of values per curve
[curve_of_row, curves] = find_groups(all_rows, curve_columns);

n_curves = height(curves);
n_time = numel(time);
curves.response_mean = nan(n_curves, n_time);
curves.response_sem = nan(n_curves, n_time);
curves.n_samples = zeros(n_curves, 1);
curves.n_sessions = zeros(n_curves, 1);
curves.n_subjects = zeros(n_curves, 1);
curves.n_units = zeros(n_curves, 1);
curves.n_trials = zeros(n_curves, 1);
if ~isempty(options.response_window)
    time_in_window = time >= options.response_window(1) & time < options.response_window(2);
    curves.window_mean = nan(n_curves, 1);
    curves.window_sem = nan(n_curves, 1);
end
sample_curves = cell(n_curves, 1);
sample_info = cell(n_curves, 1);

for curve_index = 1:n_curves
    rows = all_rows(curve_of_row == curve_index, :);        % the rows that make up this curve

    switch options.average_over
        case {'trials', 'units'}
            % every row is already one sample
            samples = rows.curve;
            samples_info = rows(:, {'session_id', 'subject_id', 'area', 'unit_id'});

        case {'sessions', 'subjects'}
            % one sample per session: the mean over all of the session's unit rows
            [session_of_row, session_id_list, subject_id_list] = findgroups(rows.session_id, rows.subject_id);
            samples = nan(numel(session_id_list), n_time);
            for session_number = 1:numel(session_id_list)
                session_rows = rows.curve(session_of_row == session_number, :);
                samples(session_number, :) = mean(session_rows, 1, 'omitnan');
            end
            samples_info = table(session_id_list, subject_id_list, 'VariableNames', {'session_id', 'subject_id'});

            if strcmp(options.average_over, 'subjects')
                % one sample per subject: the mean over the subject's session curves
                [subject_of_session, subject_list] = findgroups(samples_info.subject_id);
                subject_samples = nan(numel(subject_list), n_time);
                sessions_per_subject = zeros(numel(subject_list), 1);
                for subject_number = 1:numel(subject_list)
                    is_this_subject = subject_of_session == subject_number;
                    subject_samples(subject_number, :) = mean(samples(is_this_subject, :), 1, 'omitnan');
                    sessions_per_subject(subject_number) = sum(is_this_subject);
                end
                samples = subject_samples;
                samples_info = table(subject_list, sessions_per_subject, 'VariableNames', {'subject_id', 'n_sessions'});
            end
    end
    sample_curves{curve_index} = samples;
    sample_info{curve_index} = samples_info;

    % mean and standard error over the samples, time bin by time bin. A sample that is NaN in a bin
    % (no valid trial there) is left out of that bin, so the SEM uses the number of samples with a value
    n_valid_samples = sum(~isnan(samples), 1);
    curves.response_mean(curve_index, :) = mean(samples, 1, 'omitnan');
    curves.response_sem(curve_index, :) = std(samples, 0, 1, 'omitnan') ./ sqrt(n_valid_samples);

    % counts. Each piece appears in several rows (one per unit or trial), so count each piece once
    [~, first_row_of_piece] = unique(rows.piece_number);
    curves.n_samples(curve_index) = size(samples, 1);
    curves.n_sessions(curve_index) = numel(unique(rows.session_id));
    curves.n_subjects(curve_index) = numel(unique(rows.subject_id));
    curves.n_units(curve_index) = sum(rows.n_units_in_piece(first_row_of_piece));
    curves.n_trials(curve_index) = sum(rows.n_trials_in_piece(first_row_of_piece));

    % one number per sample (its mean over the response window), then the mean and SEM of those
    if ~isempty(options.response_window)
        window_values = mean(samples(:, time_in_window), 2, 'omitnan');
        curves.window_mean(curve_index) = mean(window_values, 'omitnan');
        curves.window_sem(curve_index) = std(window_values, 'omitnan') / sqrt(sum(~isnan(window_values)));
    end
end
if options.verbose
    fprintf('mean_response: %d curves from %d sessions, mean +- SEM over %s\n', ...
        n_curves, numel(session_ids), options.average_over);
end

% everything is returned in one struct
result = struct();
result.time = time;
result.curves = curves;
result.sample_curves = sample_curves;
result.sample_info = sample_info;
result.session_ids = session_ids;
result.selection = selection;
result.group_by = group_by;
result.options = options;
end

% =========================================================================================================
% Helper functions
% =========================================================================================================
function filled = apply_defaults(defaults, given)
% Copy every field of given over the defaults. A field that has no default is a typo, so stop with an error.
filled = defaults;
given_fields = fieldnames(given);
for field_index = 1:numel(given_fields)
    field_name = given_fields{field_index};
    if ~isfield(defaults, field_name)
        error('mean_response: unknown field ''%s''. Allowed fields: %s.', field_name, ...
            strjoin(fieldnames(defaults), ', '));
    end
    filled.(field_name) = given.(field_name);
end
end

function session_info = read_session_info(session)
% The information about one session (everything except the areas), from a cache file or a block in memory.
if ischar(session) || isstring(session)
    loaded = load(session, 'info');                         % a cache file: load only its 'info' variable
    session_info = loaded.info;
else
    session_info = rmfield(session, 'Area');                % a block from trial_block: drop the areas
    if ~isfield(session_info, 'subject_id')
        session_info.subject_id = session_info.session_id;  % a bare block has no subject id
    end
    if ~isfield(session_info, 'genotype')
        session_info.genotype = '';                         % nor a genotype
    end
end
if ischar(session_info.subject_id) || isstring(session_info.subject_id)
    session_info.subject_id = str2double(session_info.subject_id);   % stored as text, e.g. '760960650'
end
session_info.genotype = char(session_info.genotype);        % always plain text, so contains() works
end

function area_data = read_area(session, area_name)
% One area of one session: from the variable A_<area> of a cache file, or from block.Area.<area>.
if ischar(session) || isstring(session)
    variable_name = ['A_' area_name];                       % e.g. A_VISp
    variables_in_file = who('-file', session);              % the variable names, without loading anything
    if ~ismember(variable_name, variables_in_file)
        error('mean_response: %s has no %s. Add the area to cache_trial_blocks and run it again.', ...
            session, area_name);
    end
    loaded = load(session, variable_name);
    area_data = loaded.(variable_name);
else
    if ~isfield(session.Area, area_name)
        error('mean_response: the block of session %d has no area %s.', session.session_id, area_name);
    end
    area_data = session.Area.(area_name);
end
end

function [trial_group_columns, unit_group_columns] = sort_group_by_names(group_by, trials, units, ...
    session_fields, session_id)
% Sort the group_by names into trial columns and unit columns. Session fields are neither: every row
% already carries them.
trial_group_columns = {};
unit_group_columns = {};
for name_index = 1:numel(group_by)
    name = group_by{name_index};
    if ismember(name, session_fields)
        continue                                            % session_id, subject_id, genotype or area
    elseif ismember(name, trials.Properties.VariableNames)
        trial_group_columns{end + 1} = name; %#ok<AGROW>    % e.g. Speed_deg_s, state
    elseif ismember(name, units.Properties.VariableNames)
        unit_group_columns{end + 1} = name; %#ok<AGROW>     % e.g. is_rs, unit_id
    else
        error('mean_response: ''%s'' is not a trial column, a units column or a session field (session %d).', ...
            name, session_id);
    end
end
end

function [group_of_row, group_values] = find_groups(data_table, column_names)
% Group the rows of a table by the values in column_names, using MATLAB's findgroups.
%   group_of_row   the group number of each row (NaN if one of its values is missing)
%   group_values   one row per group with its values in column_names (in the order of the group numbers)
% With no column names every row is in group 1, and group_values is one row with no columns.
if isempty(column_names)
    group_of_row = ones(height(data_table), 1);
else
    group_of_row = findgroups(data_table(:, column_names));
end
% the first row of each group holds that group's values
[~, first_row_of_group] = ismember(1:max(group_of_row), group_of_row);
group_values = data_table(first_row_of_group, column_names);
end
