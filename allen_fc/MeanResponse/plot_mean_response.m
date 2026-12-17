function figure_handle = plot_mean_response(result, colour_by, panel_by)
%PLOT_MEAN_RESPONSE  Plot the curves from mean_response.m: mean as a line, +- SEM as a shaded band.
%
%   plot_mean_response(result)                              every curve in one panel, each its own colour
%   plot_mean_response(result, 'state')                     one colour per state, all in one panel
%   plot_mean_response(result, 'state', 'Speed_deg_s')      one colour per state, one panel per speed
%
%   colour_by  a column of result.curves: one colour per value. '' = one colour per curve
%   panel_by   a column of result.curves: one panel per value.  '' = everything in one panel
%   The legend names each curve by its group values and gives n, the number of samples.

if nargin < 2
    colour_by = '';
end
if nargin < 3
    panel_by = '';
end

curves = result.curves;                             % one row per curve
time = result.time;                                 % s from stimulus onset
n_curves = height(curves);

% the columns of result.curves that hold group values (everything that is not a result of the averaging)
result_columns = {'response_mean', 'response_sem', 'n_samples', 'n_sessions', 'n_subjects', ...
    'n_units', 'n_trials', 'window_mean', 'window_sem'};
group_columns = setdiff(curves.Properties.VariableNames, result_columns, 'stable');
% the legend describes each curve by the group columns that are not already in the panel title
legend_columns = setdiff(group_columns, {panel_by}, 'stable');

% ---- panel number of each curve
if isempty(panel_by)
    panel_of_curve = ones(n_curves, 1);
else
    panel_of_curve = findgroups(curves.(panel_by));
end
n_panels = max(panel_of_curve);

% ---- colour of each curve: MATLAB's default colour order
if isempty(colour_by)
    colour_of_curve = (1:n_curves)';                % every curve its own colour
else
    colour_of_curve = findgroups(curves.(colour_by));   % one colour per value of colour_by
end
colours = lines(max(colour_of_curve));
if strcmp(colour_by, 'state')
    % the colours used in the rest of this repository: running orange, stationary blue
    state_values = unique(curves.state);
    colours(state_values == 1, :) = repmat([0.85 0.33 0.10], sum(state_values == 1), 1);
    colours(state_values == 2, :) = repmat([0 0.45 0.74], sum(state_values == 2), 1);
end

% ---- the figure: panels in a grid that is about twice as wide as it is tall
n_columns = ceil(sqrt(2 * n_panels));
n_rows = ceil(n_panels / n_columns);
figure_handle = figure('Position', [50 50 min(1800, 320 * n_columns) 280 * n_rows]);

for panel_number = 1:n_panels
    subplot(n_rows, n_columns, panel_number);
    hold on;
    curves_in_panel = find(panel_of_curve == panel_number)';
    for curve_index = curves_in_panel
        response_mean = curves.response_mean(curve_index, :);
        response_sem = curves.response_sem(curve_index, :);
        colour = colours(colour_of_curve(curve_index), :);

        % the SEM band: a filled shape from mean - SEM (left to right) back along mean + SEM (right to left).
        % Bins where the SEM is NaN (e.g. a single sample) are left out of the band
        has_sem = ~isnan(response_mean) & ~isnan(response_sem);
        if any(has_sem)
            band_time = [time(has_sem), fliplr(time(has_sem))];
            band_values = [response_mean(has_sem) - response_sem(has_sem), ...
                fliplr(response_mean(has_sem) + response_sem(has_sem))];
            fill(band_time, band_values, colour, 'FaceAlpha', 0.2, 'EdgeColor', 'none', ...
                'HandleVisibility', 'off');
        end

        % the mean, named in the legend by its group values and number of samples
        line_name = sprintf('%s (n=%d)', curve_label(curves, curve_index, legend_columns), ...
            curves.n_samples(curve_index));
        plot(time, response_mean, 'Color', colour, 'LineWidth', 1.2, 'DisplayName', line_name);
    end
    xline(0, ':', 'HandleVisibility', 'off');       % stimulus onset
    if ~isempty(panel_by)
        title(curve_label(curves, curves_in_panel(1), {panel_by}), 'FontWeight', 'normal', 'Interpreter', 'none');
    end
    legend('Location', 'best', 'FontSize', 7, 'Interpreter', 'none', 'Box', 'off');
    xlabel('time from stimulus onset (s)');
    box off;
end

% the same axis limits in every panel, so they can be compared
linkaxes(findobj(figure_handle, 'Type', 'axes'), 'xy');
sgtitle(sprintf('%s, mean +- SEM over %s', result.options.signal, result.options.average_over), ...
    'Interpreter', 'none');
end

function label = curve_label(curves, curve_index, column_names)
% 'name value, name value' for the given columns of one row of result.curves, e.g. 'area VISp, state 2'
parts = cell(1, numel(column_names));
for column_index = 1:numel(column_names)
    value = curves.(column_names{column_index})(curve_index);   % one value; text columns give a 1x1 cell
    parts{column_index} = sprintf('%s %s', column_names{column_index}, char(string(value)));
end
label = strjoin(parts, ', ');
end
