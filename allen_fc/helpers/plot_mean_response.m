function fig = plot_mean_response(R, colour_by, panel_by)
%PLOT_MEAN_RESPONSE  Plot the curves from mean_response.m, mean +- SEM.
%
%   plot_mean_response(R)                               every curve in one panel
%   plot_mean_response(R, 'state')                      colour by state, one panel per other combination
%   plot_mean_response(R, 'state', 'Speed_deg_s')       colour by state, one panel per speed
%
%   colour_by  a column of R.curves: one colour per value. '' = one colour per curve
%   panel_by   a column of R.curves: one panel per value. Missing = one panel per combination of the
%              remaining group columns (area included)
%   Each title gives the panel's value; each legend entry gives n (samples) and what they are.

C = R.curves;
stat_cols = {'curve', 'sem', 'n', 'n_sessions', 'n_subjects', 'n_units', 'n_trials', 'resp', 'resp_sem'};
keys = setdiff(C.Properties.VariableNames, stat_cols, 'stable');
% columns with one value for every curve (e.g. a single area) go in the figure title, not the legends
const = keys(cellfun(@(k) height(unique(C(:, k))) == 1, keys));
if height(C) > 1, keys = setdiff(keys, const, 'stable'); else, const = {}; end
if nargin < 2, colour_by = ''; end
if nargin < 3
    panel_keys = setdiff(keys, {colour_by}, 'stable');
    if isempty(colour_by), panel_keys = {}; end
else
    panel_keys = cellstr(panel_by);
end
line_keys = setdiff(keys, panel_keys, 'stable');

if isempty(panel_keys)
    pg = ones(height(C), 1);
    np = 1;
else
    pg = findgroups(C(:, panel_keys));
    np = max(pg);
end
if isempty(colour_by)
    cg = (1:height(C))';
else
    cg = findgroups(C.(colour_by));
end
cols = lines(max(cg));
if ~isempty(colour_by) && strcmp(colour_by, 'state')   % the colours used elsewhere in this repo
    sv = unique(C.state);
    for k = 1:numel(sv)
        if sv(k) == 1, cols(k, :) = [0.85 0.33 0.10]; elseif sv(k) == 2, cols(k, :) = [0 0.45 0.74]; end
    end
end

nc = ceil(sqrt(np * 2));                         % wider than tall
nr = ceil(np / nc);
fig = figure('Position', [50 50 min(1800, 300 * nc) 260 * nr]);
t = R.t;
ax = gobjects(np, 1);
for p = 1:np
    ax(p) = subplot(nr, nc, p); hold on;
    rows = find(pg == p)';
    for r = rows
        y = C.curve(r, :);
        e = C.sem(r, :);
        col = cols(cg(r), :);
        ok = ~isnan(y) & ~isnan(e);
        if any(ok) && C.n(r) > 1
            fill([t(ok), fliplr(t(ok))], [y(ok) - e(ok), fliplr(y(ok) + e(ok))], col, ...
                'FaceAlpha', 0.2, 'EdgeColor', 'none', 'HandleVisibility', 'off');
        end
        plot(t, y, 'Color', col, 'LineWidth', 1.2, 'DisplayName', ...
            sprintf('%s (n=%d)', label(C(r, :), line_keys), C.n(r)));
    end
    xline(0, ':', 'HandleVisibility', 'off');
    title(label(C(rows(1), :), panel_keys), 'FontWeight', 'normal', 'Interpreter', 'none');
    if numel(rows) > 1 || ~isempty(line_keys)
        legend('Location', 'best', 'FontSize', 7, 'Interpreter', 'none', 'Box', 'off');
    end
    xlabel('s from onset'); box off;
end
linkaxes(ax, 'xy');
top = sprintf('%s, mean +- SEM over %s', R.opt.signal, R.opt.level);
if ~isempty(const), top = [label(C(1, :), const), ': ', top]; end
sgtitle(top, 'Interpreter', 'none');
end

function s = label(row, keys)
parts = cell(1, numel(keys));
for k = 1:numel(keys)
    v = row.(keys{k});
    if iscell(v), v = v{1}; end
    if isnumeric(v) || islogical(v), v = num2str(v); end
    parts{k} = sprintf('%s %s', keys{k}, v);
end
s = strjoin(parts, ', ');
end
