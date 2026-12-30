# The data explorer from the Makie v0.25 blog post.
# Run this file to open it in a window.
using GLMakie, Random, Statistics
using Makie: automatic

polyfit(x, y, order) = [xi^p for xi in x, p in 0:order] \ y
polyval(c, x) = sum(c[p + 1] * x^p for p in 0:(length(c) - 1))

function samples(rng, n)
    dose = round.(sort(rand(rng, n) .* 10), digits = 2)
    truth(x) = 14 + 9x - 1.55x^2 + 0.105x^3
    response = round.(truth.(dose) .+ randn(rng, n) .* 3.2, digits = 1)
    return (id = 1:n, dose = dose, response = response, group = rand(rng, ["A", "B", "C"], n))
end

function explorer(; seed = 11, accent = RGBf(0.16, 0.52, 0.46), n = 48)
    rng = MersenneTwister(seed)
    data = samples(rng, n)
    (; dose, response, group) = data
    colors = Dict(zip(["A", "B", "C"], Makie.wong_colors()[[1, 2, 6]]))

    fig = Figure(size = (1200, 700))
    Label(fig[1, 1:3], "Sample Explorer", fontsize = 22, font = :bold, halign = :left, tellwidth = false)

    table = Table(
        fig[2, 1]; data, max_visible_rows = automatic, tellheight = false,
        valign = :top, width = 300
    )

    tabs = Tabs(fig[2, 2], ["Fit", "Distributions", "Correlation"]; closable = false)
    ax = Axis(tabs[1][1, 1], title = "Dose response", xlabel = "dose", ylabel = "response")

    # the controls: two cards with one form each
    sidebar = GridLayout(fig[2, 3]; valign = :top, tellheight = false, default_rowgap = 0)
    fitcard = Card(sidebar[1, 1]; title = "Controls", width = 270)
    fit = ParamForm(
        fitcard[1, 1], (
            order = ("Linear", OneOf(["Linear", "Quadratic", "Cubic"])),
            threshold = (0.0, Between(0.0, 60.0)),
            residuals = (false, nothing),
            band = (false, nothing),
        ); labelwidth = 74, widgetwidth = 130
    )
    settings_button = Button(fitcard[2, 1]; label = "Settings…", tellwidth = false)
    selected = Card(sidebar[2, 1]; title = "Selected sample", width = 270)
    selected_text = Observable("Click a row in the table")
    Label(selected[1, 1], selected_text; tellwidth = false, justification = :left, halign = :left)

    orders = Dict("Linear" => 1, "Quadratic" => 2, "Cubic" => 3)
    xs = range(extrema(dose)..., length = 120)
    markersize = Observable(11.0)
    fitted = map(fit.values) do v
        c = polyfit(dose, response, orders[v.order])
        residual = response .- polyval.(Ref(c), dose)
        return (curve = polyval.(Ref(c), xs), at_samples = response .- residual, sigma = std(residual))
    end
    band!(
        ax, xs, map(f -> f.curve .- 1.96 * f.sigma, fitted), map(f -> f.curve .+ 1.96 * f.sigma, fitted);
        color = (accent, 0.15), visible = map(v -> v.band, fit.values)
    )
    rangebars!(
        ax, dose, map(f -> minmax.(response, f.at_samples), fitted);
        color = (:gray40, 0.55), linewidth = 1, visible = map(v -> v.residuals, fit.values)
    )
    lines!(ax, xs, map(f -> f.curve, fitted); color = accent, linewidth = 3, label = "fit")
    for name in ("A", "B", "C")
        idx = findall(==(name), group)
        cols = map(fit.values) do v
            return [(colors[name], response[i] >= v.threshold ? 1.0 : 0.15) for i in idx]
        end
        scatter!(
            ax, dose[idx], response[idx]; color = cols, markersize,
            strokecolor = :white, strokewidth = 0.5, label = name => (; color = colors[name])
        )
    end
    hlines!(ax, map(v -> v.threshold, fit.values); color = :gray50, linestyle = :dash)
    count_text = map(v -> "$(count(>=(v.threshold), response)) / $n above threshold", fit.values)
    text!(ax, 0.02, 0.98; text = count_text, space = :relative, align = (:left, :top))
    axislegend(ax; position = :rb, orientation = :horizontal)

    # clicking a row marks the sample in the plot
    marked = Observable(Point2f(NaN))
    scatter!(
        ax, marked; markersize = map(s -> s + 12, markersize), color = :transparent,
        strokecolor = accent, strokewidth = 3
    )
    on(table, table.row_click) do click
        s = click.data
        marked[] = Point2f(s.dose, s.response)
        selected_text[] = "Sample $(s.id), group $(s.group)\ndose $(s.dose), response $(s.response)"
    end

    ax2 = Axis(tabs[2][1, 1], title = "Response by group", xlabel = "response")
    for name in ("A", "B", "C")
        hist!(ax2, response[group .== name]; bins = 0:5:60, color = (colors[name], 0.5), label = name)
    end
    axislegend(ax2)

    features = hcat(dose, response, dose .^ 2, response .- polyval.(Ref(polyfit(dose, response, 1)), dose))
    ticks = (1:4, ["dose", "resp", "dose²", "resid"])
    ax3 = Axis(tabs[3][1, 1]; title = "Correlation", xticks = ticks, yticks = ticks)
    hm = heatmap!(ax3, cor(features); colormap = :RdBu, colorrange = (-1, 1))
    Colorbar(tabs[3][1, 2], hm)

    modal = Modal(fig; title = "Axis settings")
    settings = ParamForm(
        modal[1, 1], (
            markersize = (11.0, Between(6.0, 26.0)),
            grid = (true, nothing),
            heading = ("Dose response", nothing),
        ); labelwidth = 90, widgetwidth = 180
    )
    on(settings.values) do v
        markersize[] = v.markersize
        ax.xgridvisible = v.grid
        ax.ygridvisible = v.grid
        ax.title = v.heading
    end
    on(_ -> open!(modal), settings_button.clicks)

    # axes inside of tabs are not the figure's current axis, so the toolbar gets it explicitly
    toolbar = Makie.HoverMenu(fig[1, 1:3]; target_axis = ax)
    colsize!(fig.layout, 1, Fixed(300))
    colsize!(fig.layout, 3, Fixed(270))
    return (; fig, table, tabs, ax, fit, settings_button, modal, settings, toolbar)
end

function show_explorer(; accent = RGBf(0.16, 0.52, 0.46))
    return with_theme(colors = Makie.derive_colors(; accent)) do
        return display(explorer(; accent).fig)
    end
end

isinteractive() && show_explorer()
