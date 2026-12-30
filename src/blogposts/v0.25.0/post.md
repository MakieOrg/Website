# Makie 0.25

The [last release](https://makie.org/website/blogposts/v0.24.0/) replaced Observables with a compute graph inside of plots, and v0.25 does the same for blocks.
It also adds the blocks that were missing to build whole applications, shows images the right way up, draws proper outlines on meshes and lets other packages take over how text is rendered.

Most plotting code should continue to work.
These are the changes you are most likely to notice:

- `image(img)` renders upright, so any `rotr90` you added to get there has to go.
- `record` and `VideoStream` need `FFMPEG_jll` in your environment.
- `text` no longer accepts per-character attributes, use `rich` text instead.
- `merge` for `Attributes` and `Theme` now lets later arguments win, like it does for `Dict`.
- Computations in recipes return `skip_update` instead of `nothing` to skip an update.

## Building GUIs with Makie [#5702](https://github.com/MakieOrg/Makie.jl/pull/5702)

Makie now has the blocks you need for larger applications: tabs, dialogs, tables, forms and scrolling lists.
We developed them together with [VideoEditor.jl](https://github.com/SimonDanisch/VideoEditor.jl), a video editor whose complete interface is a Makie figure.
Here it edits a clip rendered with [RayMakie](https://makie.org/website/blogposts/raytracing/):

![VideoEditor.jl editing a LEGO scene](./images/videoeditor.mp4)

This also works for smaller tools, like this data explorer ([source code](https://github.com/MakieOrg/Website/blob/main/src/blogposts/v0.25.0/sample-explorer.jl)):

![Data explorer built with the new blocks](./images/sample-explorer.mp4)

### Toolbar, Automatic Legends and Colorbars

Every figure can now create its own legend and colorbar, and show a small toolbar:

```julia
# no-eval
using GLMakie

xs = range(0, 10, 60)
fig, ax, pl = scatter(
    xs, sin.(xs) .+ 0.1 .* cos.(17 .* xs), color = xs, label = "samples",
    figure = (gui = true, legend = true, colorbar = (label = "time",))
)

# the legend picks up plots that are added later
lines!(ax, 0 .. 10, sin, color = :gray50, label = "sin(x)")
hlines!(ax, [-1, 1], color = :tomato, linestyle = :dash, label = "bounds")
```

![Automatic legend, colorbar and toolbar](./images/auto-gui.mp4)

- `gui = true` adds a toolbar at the top of the figure to save it, copy it to the clipboard or reset the axis limits.
- `legend = true` creates a legend as soon as the axis contains a plot with a `label`.
- `colorbar = true` creates a colorbar if the first plot in the axis has a colormap.

Instead of `true` you can pass a named tuple with options for `Legend` or `Colorbar`.
`position` places them either on top of the axis with a symbol like `:lt`, or in a cell of the layout like `[1, 2]`.

To get this for all your figures, add it to your theme:

```julia
# no-eval
set_theme!(Figure = (gui = true, legend = true, colorbar = true))
```

### New Blocks

![The new blocks](./images/new-blocks.png)

| Block | Description |
| :--- | :--- |
| [`Tabs`](https://docs.makie.org/dev/reference/blocks/tabs) | Switches between panels. Tabs can be added, removed and closed at runtime. |
| [`ScrollArea`](https://docs.makie.org/dev/reference/blocks/scrollarea) | Clips its content to a layout cell and scrolls when it doesn't fit. |
| [`Card`](https://docs.makie.org/dev/reference/blocks/card) | A titled panel that can be folded, hidden and selected. |
| [`Modal`](https://docs.makie.org/dev/reference/blocks/modal) | A dialog that dims the figure and blocks input to everything behind it. |
| [`ParamForm`](https://docs.makie.org/dev/reference/blocks/paramform) | Creates labelled input widgets from a named tuple and validates their values. |
| [`Table`](https://docs.makie.org/dev/reference/blocks/table) | Shows tabular data with sorting, scrolling, selection and click events. |
| [`Spinner`](https://docs.makie.org/dev/reference/blocks/spinner) | Indicates that something is still running. |

You place content in `Tabs`, `ScrollArea`, `Card` and `Modal` by indexing, just like in a figure.

`ParamForm` is the quickest way from a set of parameters to a user interface.
Default values and constraints pick the widgets, and all values are available in `form.values`:

```julia
using GLMakie
GLMakie.activate!(px_per_unit = 2)

fig = Figure(size = (800, 350))
ax = Axis(fig[1, 1], limits = (0, 10, -3, 3))
card = Card(fig[1, 2], title = "Wave", width = 290, valign = :top, tellheight = false)
form = ParamForm(card[1, 1], (
    amplitude = (2.0, Between(0.0, 3.0)),
    frequency = (1.5, Between(0.1, 5.0)),
    shape = ("sine", OneOf(["sine", "square"])),
    markers = (true, nothing),
))

xs = range(0, 10, 200)
ys = map(form.values) do (; amplitude, frequency, shape)
    wave = shape == "sine" ? sin : sign ∘ sin
    return amplitude .* wave.(frequency .* xs)
end
lines!(ax, xs, ys)
show_markers = map(v -> v.markers, form.values)
scatter!(ax, xs[1:10:end], map(y -> y[1:10:end], ys), visible = show_markers)
fig
```

### Colors

All widgets now take their colors from a shared `colors` entry in the theme.
`Makie.derive_colors` generates a full set from an accent, a contrast and a background color:

```julia
# no-eval
background, text = RGBf(0.08, 0.11, 0.09), RGBf(0.86, 0.96, 0.87)
set_theme!(
    backgroundcolor = background, textcolor = text,
    colors = Makie.derive_colors(;
        accent = RGBf(0.4, 0.85, 0.55), contrast = text, background
    )
)
```

This is the data explorer with two other color schemes, where we also adjusted the colors of `Axis`, `Legend` and `Table`:

![Warm light color scheme](./images/theme-warm.png)

![Dark green color scheme](./images/theme-dark.png)


## Complex Recipes/Block Recipes

Plot recipes allow you to define a new plot as a combination of other plots.
The same is now possible with blocks.
You can define a new block type with `@Block` and implement it as a combination of other blocks in a layout with a `initialize_block!` method.
The result can then be placed in a figure like any other block.

```julia
# no-eval
# Block recipes can be added to a figure like any other block
fig = Figure()
block = MyBlock(fig[1, 1], rand(10))

# Blocks are now also allowed to directly create figures:
fig, block = MyBlock(rand(10))
```

### Short example

A fairly minimal `MyBlock` implementation may look like this:

```julia
@Block MyBlock (positions,) begin
    @attributes begin
        "Color of scatter markers"
        color = :red
    end
end

Makie.conversion_trait(::Type{<:MyBlock}) = PointBased()

function Makie.initialize_block!(b::MyBlock)
    ax = Axis(b[1, 1])
    scatter!(ax, b.positions, color = b.color, label = "Scatter Plot")
    Legend(b[0, 1], ax, tellwidth = false, tellheight = true)
    return
end

f, b = MyBlock(rand(10), color = :orange)
```

The `@Block` macro defines the name of the new block as `MyBlock`.
It then defines the name for converted arguments as `positions`.
Finally it defines a single attribute `color` with a docstring in an `@attributes begin ... end` block.
Note that blocks require converted arguments to be named for argument processing to succeed.
There is no fallback name like in `@recipe`.

After the macro there is an overload of `conversion_trait` for the new block type.
This tells the conversion pipeline how to convert the arguments given to `MyBlock`.
The result will be contained in `block.positions`, just like with `@recipe`.

The final part is the `initialize_block!(b::MyBlock)` implementation, which is analogous to `plot!(p::MyPlot)` for plot recipes.
Here the blocks that make up `MyBlock` are added to the parent `b`.
For this, the parent block acts like a `GridLayout` or `Figure`.
Note that plots can also be added in a Block recipe, given an appropriate axis is created.


#### Working with recipe blocks

The content of a recipe block can be accessed and manipulated in the same way it is in `initialize_block!()`.
If you wanted to add another plot to the axis of `MyBlock` you could do so with `plot!(b[1, 1], ...)`.
If you wanted to add another block, you can add it with e.g. `Label(b[-1, 1], "Title")`.
If you want to get the Axis block out of `b`, you can grab it from `ax = b.blocks[1]`.
From there you can access the plots added to the axis `ax.scene.plots`.

![MyBlock with another plot and a title](./images/block-recipe.png)


#### `@Block` macro

The example above does not include all the options the `@Block` macro provides.
A more feature complete example would be:

```julia
# no-eval
abstract type ParentType <: Block end

@Block MyBlock <: ParentType (positions::Vector{<:Point},) begin
    field1
    field2::Int
    @attributes begin
        # undocumented
        attribute1 = 1
        "documented"
        attribute2 = 2
        "documented + typed"
        attribute3::Int = 3
    end
end
```

This adds:
- a parent type `<: ParentType` for the block
- a type annotation `::Vector{<:Point}` for the converted arguments, enabling type checks
- an untyped `field1` and typed `field2` which will be added to the `MyBlock` struct directly
- an undocumented `attribute1` and a typed `attribute3`

Adding a type annotation to an attribute causes the attribute to be passed to `Makie.convert_for_attribute(TargetType, value)`, after which it must be of the given type.
If the target type is not already handled by Makie and requires a conversion, a new method of `Makie.convert_for_attribute(::Type{TargetType}, value)` needs to be implemented.

#### Argument Conversions

Internally the only difference with argument handling between plot and block recipes is that block recipes do not include dim converts.
This means that blocks call the same `convert_arguments` interface, just with a block instead of a plot.
You can thus define `conversion_trait(::Type{MyBlock})` or `convert_arguments(::Type{MyBlock}, args...)` just like with plots.
You can also use the `used_attributes()` interface to mark attributes (or more generally keyword arguments) as used by `convert_arguments()`.
(Using `<:MyBlock` is not necessary here because blocks are not a parametric type.)

### Traditional Blocks

The changes made to the block infrastructure should have little effect on pre-0.25 blocks.
The main change for them is that attributes moved from fields to a compute graph.
This should not break old `initialize_block!()` implementations, as attributes can be accessed the same way they did before and they can be treated as Observables.
Using `notify(block.attribute)` to initialize observable chains of a block should also continue to work, even if the attribute is now a compute graph node.



## Upright Images [#5638](https://github.com/MakieOrg/Makie.jl/pull/5638)

If you ever plotted a photo with Makie, you probably wrote `image(rotr90(img))`.
This is no longer necessary:

```julia
using CairoMakie
CairoMakie.activate!()

cow = Makie.loadasset("cow.png")

f = Figure(size = (800, 350))
old_axis = (title = "before", yreversed = false, aspect = nothing)
image(f[1, 1], cow, transpose = false, axis = old_axis)
image(f[1, 2], cow, axis = (title = "v0.25",))
f
```

`image` now treats the first index as the row, like image packages do.
If it creates an axis, it also sets `yreversed = true` and `aspect = DataAspect()`.
`heatmap` is meant for data on a grid and still uses x first.

Pixel centers now lie on integers, so `img[i, j]` is centered at `x = j, y = i` and you can annotate an image with its indices:

```julia
brightness = [exp(-((i - 12)^2 + (j - 30)^2) / 50) + 0.2rand() for i in 1:30, j in 1:45]
i, j = Tuple(argmax(brightness))

f, ax, pl = image(brightness, interpolate = false, figure = (size = (500, 350),))
scatter!(ax, j, i, marker = '○', markersize = 40, color = :red)
f
```

To update existing code:

| Before | Now |
| :--- | :--- |
| `image(rotr90(img))` | `image(img)` |
| `image(data)` with x as the first dimension | `image(data, transpose = false, axis = (yreversed = false,))` or `heatmap(data)` |
| `image(img)` spanning `0..w` and `0..h` | `image(0..w, 0..h, img)` |

Note that `image!` does not change an axis that already exists.
If you create it yourself, use `Axis(f[1, 1], yreversed = true, aspect = DataAspect())`.

## Mesh Strokes [#5727](https://github.com/MakieOrg/Makie.jl/pull/5727)

`mesh` and `surface` can now draw their own edges with `strokewidth`, `strokecolor` and `strokeedges`.
Unlike a `wireframe` on top of the mesh, they don't fight with the faces for depth, and quads don't show their diagonals:

![Comparison of wireframe and stroke](./images/stroke-comparison.png)

Strokes can also be transparent, which cuts the edges out of the surface:

```julia
using GLMakie
using GLMakie.GeometryBasics
GLMakie.activate!(px_per_unit = 2)

# a torus made of quads
us, vs = range(0, 2pi, 33)[1:(end - 1)], range(0, 2pi, 17)[1:(end - 1)]
ps = map(Iterators.product(us, vs)) do (u, v)
    r = 1 + 0.4cos(v)
    return Point3f(r * cos(u), r * sin(u), 0.4sin(v))
end
index(i, j) = LinearIndices(ps)[mod1(i, end), mod1(j, end)]
quads = [
    QuadFace(index(i, j), index(i + 1, j), index(i + 1, j + 1), index(i, j + 1))
        for i in 1:32, j in 1:16
]
torus = GeometryBasics.Mesh(vec(ps), vec(quads))

f = Figure(size = (1000, 300), figure_padding = 0)
kwargs = (strokeedges = :all, axis = (type = LScene, show_axis = false))
mesh(f[1, 1], torus; color = :orange, strokecolor = :black, strokewidth = 1.5, kwargs...)
mesh(f[1, 2], torus; color = :orange, strokecolor = :transparent, strokewidth = 5, kwargs...)
mesh(
    f[1, 3], torus; color = :transparent, transparency = true,
    strokecolor = :black, strokewidth = 1.5, kwargs...
)
f
```

`strokeedges = :boundary` (default) only draws edges that belong to a single face, i.e. the outline.
`:all` includes the edges between faces.

### Mesh Rendering in CairoMakie

CairoMakie often drew the faces of 3D meshes in the wrong order, because Cairo has no depth buffer.
It now has a software rasterizer for the plots where that matters, which gets close to GLMakie.
This is the figure from above in CairoMakie:

```julia
using CairoMakie
CairoMakie.activate!()
f
```

## Text [#5717](https://github.com/MakieOrg/Makie.jl/pull/5717)

Other packages can now take over how text is rendered, for example to use an actual TeX installation.
We're working on LaTeX and Typst handlers for [MakieTeX](https://github.com/MakieOrg/MakieTeX.jl/pull/73).
All text in this figure was rendered by TeX:

![Figure with text rendered by TeX](./images/text-latex.png)

A package does this by adding a `Makie.layout_text` method for its own handler type.
You select the handler with the `text_handler` attribute or in the theme, where it also applies to titles, labels, ticks and legends.
This small example adds bold and italic text with Markdown syntax:

```julia
using CairoMakie
CairoMakie.activate!()

struct MarkdownText end

function Makie.layout_text(::MarkdownText, str::String, attributes::Makie.TextAttributes)
    parts = map(eachmatch(r"\*\*(.+?)\*\*|\*(.+?)\*|[^*]+", str)) do m
        bold, italic = m.captures
        isnothing(bold) || return rich(String(bold), font = :bold)
        isnothing(italic) || return rich(String(italic), font = :italic)
        return String(m.match)
    end
    # let Makie lay out the rich text
    return Makie.layout_text(nothing, rich(parts...), attributes)
end

with_theme(text_handler = MarkdownText()) do
    f, ax, p = lines(
        0 .. 10, x -> exp(-0.3x) * cos(2x), label = "*damped* oscillation",
        figure = (size = (600, 350),),
        axis = (
            title = "A title with *italic* and **bold** text", titlefont = :regular,
            xlabel = "time *t* in **seconds**",
        )
    )
    axislegend(ax)
    f
end
```

### Glyphs

`text` is now a recipe on top of a new `Glyphs` primitive and no longer repeats the layout when only the position or color changes.
With 4000 strings in CairoMakie, a color update went from 32.4 ms to 5.0 ms, and a position update from 33.8 ms to 0.1 ms.
If you read render attributes like `sdf_uv` or `quad_offset` from a `text` plot, you can now find them in its `Glyphs` child.

### Breaking Changes

- `color`, `strokecolor`, `strokewidth`, `fontsize` and `rotation` can be set per string, but no longer per character. Use `rich` text to style parts of a string.
- `align = (halign, :baseline)` now places `rich` text and `LaTeXString`s on their baseline, like it does for normal strings.
- With `justification = automatic`, a numeric `halign` is also used to justify lines.
- Text should be passed as `text(positions, text = strings)`. Passing strings as arguments or using `position` is deprecated.

## Dim Converts

### General

Dim converts are Makie's system for handling dates and time, units, categorical data and other data that needs to synchronize across plots.
Up until 0.25, this only worked with `x, y` and `x, y, z` data, meaning data where each plot argument represents one dimension and either 2 or 3 were present.
The system has now been expanded to also allow point-like data, different argument orders (e.g. `y, x`), arguments that are not dimensional (e.g. the matrix passed to image) as well as multiple arguments acting in the same dimension.
As a result almost every plot now works with dim converts.

```julia
using CairoMakie
using Makie.Unitful
```

```julia
cow = Makie.loadasset("cow.png")
f,a,p = image(0u"s" .. 10u"s", 0u"m" .. 10u"m", cow)
scatter!(
    a, [(3.4u"s", 4u"m"), (6.5u"s", 4.1u"m")],
    color = :black, markersize = 20, strokewidth = 10, strokecolor = :white, marker = Circle
)
barplot!(
    a, (1:9) .* u"m", 3 .* cos.(-0.5:0.3:1.9).^2 .* u"s", direction = :x,
    color = 1:9, strokewidth = 2
)
hlines!(
    a, (1:9) .* u"m", xmin = 1 .- 0.3 .* cos.(-0.5:0.3:1.9).^2,
    color = 1:9, linewidth = 10
)
f
```

We also added some more dim converts related attributes to `Axis` and `Axis3`.
You can use `x_unit_in_ticklabel` (etc.) to toggle units (or Dates, Categorical values) appearing in ticklabels, `x_unit_in_label` (etc.) to toggle them in axis labels, and `xlabel_suffix` (etc.) to set a formatter for units in axis labels.

![Options for units in tick labels and axis labels](./images/dim-convert-labels.png)


To make dim converts compatible with all the different argument structures recipes may have we added two new interface functions: `Makie.argument_dims()` and `Makie.argument_dim_kwargs()`.
The first allows you to map arguments to the dimensions they should convert with.
The second allows you to mark attributes to be passed to `argument_dims()` as keyword arguments, so they can be included in that decision.

```julia
# no-eval
# If MyPlot is called with two arguments, they are dimension 1 and 2
Makie.argument_dims(::Type{<:MyPlot}, x, y) = (1, 2)

# A vector of points has an inner set of dimensions
Makie.argument_dims(::Type{<:MyPlot}, ps::Vector{<:Point{N}}) where {N} = (1:N,)

# If the first argument is a function it should not be dim converted
Makie.argument_dims(::Type{<:MyPlot}, f::Function, x) = (0, 1)

# The last argument acts in the x or y dimension depending on "direction"
Makie.argument_dim_kwargs(::Type{<:MyPlot}) = (:direction,)
function Makie.argument_dims(::Type{<:MyPlot}, x, y, w; direction)
    return (1, 2, ifelse(direction == :x, 1, 2))
end
```

Note that the default `argument_dims` can already handle point-like data and x, y(, z) data.
If included via `argument_dim_kwargs` it will also handle `direction` and `orientation`.

![Units follow the direction of a barplot](./images/argument-dims.png)


### Color dim converts

Dim converts have been made available for `color` inputs or more specifically values that map to colors through colormapping.
This does not just affect the `color` attributes, but also color-like arguments like the matrix passed to a `heatmap`.
As such the following can now be processed:

```julia
using CairoMakie
using Dates

f, a, p = heatmap(Second.(rand(1:60, 10, 10)))
Colorbar(f[1, 2], p)
f
```

Arguments that use the color dim convert should be marked as dimension 4 in `Makie.argument_dims`.
If needed, the arguments will then be processed by color dim converts.

Note that color dim converts are not shared across plots by default.
If you want two plots to use the same dim convert you have to explicitly pass `plot!(..., color_dim_convert = other.color_dim_convert)`.
The reason for this is that color values interact with a bunch of other attributes whose handling isn't clear.
Specifically the colormap, colorrange, lowclip, highclip, nan_color and colorscale could all be required to match for sharing, or allowed to differ, or be something that is shared alongside the dim convert.


## Attributes and Themes

### Observable Wrapping [#5808](https://github.com/MakieOrg/Makie.jl/pull/5808)

`Attributes` used to act as the container for plot and block attributes.
Since those needed to be updatable, every entry was converted to an Observable.
Now that we use compute graphs for plot and block attributes, this behavior is no longer needed.
As such we removed the automatic Observable wrapping from `Attributes` (and the alias `Theme`).

### DocumentedAttributes Refactor [#5620](https://github.com/MakieOrg/Makie.jl/pull/5620)

We have refactored `DocumentedAttributes`, which represents the default attributes of a `Plot` and now also `Block`.
While most of this refactor is internal, it may still be useful to explain the new state of things.

`DocumentedAttributes` are created with `@recipe`, `@Block` (inside an `@attributes` block) or more directly by `@DocumentedAttributes`.
All of them are now processed by the same underlying code and follow the same syntax.
Ignoring nested attributes (discussed below), the current syntax is basically just a combination of what plots and blocks used.

```julia
# no-eval
dattr = @DocumentedAttributes begin
    # simple, undocumented entry
    attr = 1

    # with documentation
    "This sets the color of something"
    color = :red

    # type annotations (currently ignored by plots)
    typed::Float32 = 1f0

    # Inherited from theme, with 1 as the fallback value
    themed_attr = @inherit theme_key 1
    # There are a lot of variants of this. Variations include:
    # - `theme_key` can be a Symbol, or a tuple of either for nested theme entries.
    # - The fallback value can be omitted.
    # - A callback can be added as the first value @inherit callback theme_key fallback
    # - Inherit(...) and inherit(...) can be used instead of @inherit

    # Other `DocumentedAttributes` can be inserted with:
    other_attr...
    # Typically: `Makie.mixin_generic_plot_attributes()...`
    # Or: `Makie.filtered_attributes(Scatter, exclude/allow = ...)...`
end
```

Note that blocks now always insert a few layouting related attributes via `Makie.mixin_block_layout_attributes()...`.
If these aren't changed (added with a different value or docstring) they can be omitted.

The refactor also touched the initialization of Plot and Block attributes.
There may be some subtle changes here due to bugs/unclear behavior.
They now prioritize different sources consistently, in the following order:

1. Keyword Arguments
2. Attribute passthrough (e.g. `attr` in `plot!(parent, attr, args...; kwargs...)`)
3. Theme overwrites, i.e. `theme[Plot/Block type][attribute name]`
4. Defaults from `DocumentedAttributes`
   1. If the entry inherits, use `theme[theme_key]`, otherwise the value
   2. If the entry can't inherit, use the `fallback`

![Priority of attribute sources](./images/attribute-priority.png)


### Attribute Deprecations [#5903](https://github.com/MakieOrg/Makie.jl/pull/5903)

You can now use `@deprecate old new` within `@recipe`, `@DocumentedAttributes` or the `@attributes` section of `@Block` to mark an attribute as deprecated.
The `new` attribute needs to be defined normally.
The `old` one can be defined and will default to the value of the new attribute.
A custom deprecation warning can be added with a string above the `@deprecate` expression, just like a docstring for normal attributes.
When creating a plot or Block, both the new and old attributes are added as inputs.
Their content is then merged such that the most recently updated value is available in `attr.new`.

### Nested Plot and Block Attributes [#5482](https://github.com/MakieOrg/Makie.jl/pull/5482), [#5620](https://github.com/MakieOrg/Makie.jl/pull/5620)

With 0.25 nested attributes are now supported directly by the compute graph.

#### Makie before 0.25

Since 0.24 nested attributes were more or less broken. Defining them in a recipe

```julia
# no-eval
@recipe MyPlot begin
    outer = Attributes(
        inner1 = 1.0,
        inner2 = 1
    )
end
```

would not create some kind of nested compute graph structure.
Instead the `Attributes` would be treated like any other default value, i.e. as the initial value of the `plot.outer` node.
As a result accessing nested attributes required fetching the node first `outer = plot.outer[]` and then working with the enclosed observable `outer.inner1`.
In a recipe this means either working with them as observables or adding them as inputs with `add_input!(plot, :outer_inner1, plot.outer[].inner1)`.
In either case a user could break interactivity by updating `plot.outer = Attributes(...)`.
Furthermore calling `myplot(..., outer = (x = 2.0,))` would not validate names and overwrite `outer` entirely rather than merging with the nested defaults.
All of this is also true for the old `@recipe ... do scene ... end` style of recipes.

#### Makie after 0.25

With the 0.25 release nested attributes are now supported in a consistent manner across (new) plot and Block recipes.

![Nested attributes before and after 0.25](./images/nested-attributes.png)


##### Nested Attribute Definition

`@attributes begin ... end` blocks are used to define nested attributes.
Docstrings can be added not just to the inner "leaf" attributes, but also to the branches containing them.

```julia
# no-eval
@recipe MyPlot begin
    "outer container"
    outer = @attributes begin
        "inner1"
        inner1 = 1.0
        inner2 = 1
    end
end
```

These docstrings can be queried with `?MyPlot.outer` or `help(MyPlot, :outer, :inner1)` for nested attributes.
Mixin expressions, e.g. `Makie.documented_attributes(Scatter)...` can also be used within an `@attributes` block.

**Note:** The old `@recipe .... do scene ... end` style of recipes now translates `Attributes()` to `@attributes` blocks.
The newer `@recipe ... begin ... end` style does not, and instead continues to treat them as values.

##### Access and Updates

Nested attributes are converted to individual compute nodes.
Their names are a merged version of their nesting path, e.g. `Symbol("outer.inner1")`.
They can be accessed using that name directly, or more comfortably using nested `getindex` or `getproperty` expressions:

```julia
# no-eval
plot[Symbol("outer.inner1")]
plot.outer.inner1
plot[:outer][:inner1]
```

Accessing an incomplete path, e.g. `plot.outer`, will show all the attributes inside that branch.

Attributes can be updated with `setproperty` and `setindex` expressions just like unnested attributes.
`update!()` allows the merged name or tuples to be used to refer to an attribute.
Additionally plots also allow a branch to be updated with a dict-like container.

```julia
# no-eval
plot[Symbol("outer.inner1")] = 1
plot.outer.inner1 = 1
plot[:outer][:inner1] = 1
update!(plot, Symbol("outer.inner1") => 1)
update!(plot, Dict((:outer, :inner1) => 1))
plot.outer = Dict(:inner1 => 1)
```

![Updating nested attributes of a Table](./images/nested-table.png)


##### Computations

Since nested attributes lower to individual compute nodes they can be addressed without problems.
They can be referred to by a tuple or a merged symbol, or they can directly be passed as a node.
Outputs can be created in nested scope if their name is given as a tuple.

```julia
# no-eval
# by name
map!(plot, [(:outer, :inner1), Symbol("outer.inner2")], :output) do x1, x2
    ...
end
# creates: plot.output

# explicit node (can be mixed)
map!(plot, [plot.outer.inner1, (:outer, :inner2)], (:outer, :output)) do x1, x2
    ...
end
# creates: plot.outer.output
```

Computations can also be defined relative to a nesting scope, e.g. `plot.outer`.
The input and output names are then evaluated relative to that scope, e.g. `:inner1` will refer to `plot.outer.inner1`.
This can be useful if you have a set of computations that needs to act in different contexts.
For example `Axis` now has an `xaxis` and `yaxis` scope which contains the respective tick and label calculations.

```julia
# no-eval
# scoped (explicitly passed nodes can escape scope)
map!(plot.outer, [:inner1, plot.other], :output) do x1, x2
    ...
end
# creates: plot.outer.output
```

#### Old Recipes

Old recipes, e.g.

```julia
# no-eval
@recipe MyPlot do scene
    return Attributes(
        a = 1,
        b = theme(scene, :markercolor)
    )
end
```

are now marked as deprecated.
The `@recipe ... begin ... end` style (Makie 0.21+) should be used instead.
The translation should be relatively straight forward:
- the outer most `Attributes()` call is dropped
- `theme(scene, :key)` translates to `@inherit :key`
- nested `Attributes(...)` translate to `@attributes begin ... end`
- `default_theme(scene, PlotType)` translates to `documented_attributes(PlotType)`, `filtered_attributes(PlotType)` or explicitly defining attributes depending on its usage

And additionally you will be able to set docstrings by adding a string above an attribute definition.

The example above translates to:

```julia
# no-eval
@recipe MyPlot begin
    a = 1
    b = @inherit :markercolor
end
```

Note that `?Makie.@DocumentedAttributes` now documents the syntax for attributes within `@recipe`, `@Block` and `Makie.@DocumentedAttributes`.




## DataInspector [#5241](https://github.com/MakieOrg/Makie.jl/pull/5241)

Makie 0.25 includes a full rework of `DataInspector`.

### Usage

From an end-user perspective the changes include:
- `inspector_label` now consistently works when set in recipe plots
- `inspector_label` can now be a plain `String` or `Vector{String}` to define a label per plot or per plot element (e.g. marker)
- the callback version of `inspector_label` is now called with `(::Makie.PlotElement, ::Point)`
- `DataInspector` is now per scene rather than global, meaning that `DataInspector(axis)` only considers the plots in the axis.
- persistent tooltips have been added
- `inspector_hover` and `inspector_clear` have been removed
- `DataInspector` attributes have been reorganized into a nested ComputeGraph. For example, `inspector.attributes.indicator_color` is now available as `inspector.attributes.indicator.color` or more simply `inspector.indicator.color`. The tooltip is now also more style-able as more of its attributes are available under `inspector.tooltip.[...]`.

![Tooltips with custom labels and indicators](./images/datainspector.mp4)


### Extension

The extension interface of DataInspector has changed more drastically.
Previously if you wanted a specialized tooltip for a recipe you needed to implement a `show_data()` method.
Given the picked primitive plot, it should figure out the position of the tooltip, the displayed label, update the tooltip and optionally manage indicator plots.
After the rework this functionality has been broken up into multiple components/methods.
This means that if you just want to change the default label you no longer have to implement everything else as well.

![From the picked plot to the tooltip](./images/inspector-overview.png)


#### Accessors

The first function of the new interface is `Makie.get_accessor(plot, idx, plot_stack)` which should produce a `Makie.AbstractElementAccessor`.
These accessors abstract the element of the plot that has been picked, i.e. the element the cursor is hovering.
This can be, for example, a `Makie.IndexedAccessor{1}` referring to the n-th marker of a scatter plot, or a `Makie.InterpolatedAccessor{2}` referring to an interpolated point on a surface plot.
When a recipe has a different data format from its child plots, i.e. a different number of data points (e.g. errorbars), a different dimensionality (e.g. spy) or different interpolation behavior (e.g. barplot), it should add a method here.

The arguments of the `get_accessor` function are the `plot` for which the accessor should be produced, the `idx` of the underlying `pick` call and the `plot_stack` containing a trace down to the plot returned by `pick`.
When you need to extend this method, you can usually transform the results of the child plot types.

```julia
# no-eval
function Makie.get_accessor(plot::MyPlot, idx, plot_stack::Tuple{<:ChildPlotType, Vararg{Plot}})
    accessor = Makie.get_accessor(first(plot_stack), idx, Base.tail(plot_stack))
    # grab the indices (and interpolation information) and adjust them to fit
    # your plot type
    return Makie.IndexedAccessor(my_idx, my_size)
end
```

![Accessors for a marker and for an interpolated point](./images/inspector-accessors.png)


#### Tooltip Positions

The second function you can extend is `get_tooltip_position(element::PlotElement{<:PlotType})`.
It is responsible for extracting the position of the tooltip from a plot.
To do this it gets a `PlotElement` which bundles the accessor with the (top level) plot.
When accessing plot attributes or arguments from a PlotElement, the index/interpolation it includes is automatically applied.

This method typically needs to be implemented when a specialized `get_accessor` is implemented, or if the tooltip should be moved from its default position.
Since the `PlotElement` automates picking the correct (interpolated) element, this method usually just grabs a few values and combines them.
For example:

```julia
# no-eval
function Makie.get_tooltip_position(element::PlotElement{<:MyPlot})
    x = element.xs
    y = element.ys
    flip = element.direction === :x
    return ifelse(flip, Point(y, x), Point(x, y))
end
```

Note that these methods should not be defined recursively.
Doing so may cause the tooltip to use the wrong transformations.

![Tooltip positions of a vertical and a horizontal barplot](./images/inspector-positions.png)


#### Tooltip Labels

The (default) tooltip labels are similarly generated from a `PlotElement` using `get_default_tooltip_label(element, pos)`, where `pos` is the tooltip position from above.
This method can return either data to be transformed into a string, or a string itself.

```julia
# no-eval
Makie.get_default_tooltip_label(element::PlotElement{<:MyPlot}, pos) = element.ys
```

You can also overwrite `get_default_tooltip_label(formatter, element, pos)` if you want to avoid or directly use the string formatter.

```julia
# no-eval
function Makie.get_default_tooltip_label(formatter, element::PlotElement{<:MyPlot}, pos)
    return "Count " * Makie.apply_tooltip_format(formatter, element.ys)
end
```

These functions will be skipped if `inspector_label` is set for the plot.

![Default and custom tooltip labels](./images/inspector-labels.png)


#### Indicators

To add indicators to a DataInspector tooltip `update_indicator!(inspector::DataInspector, element::PlotElement, position)` should be implemented.
An indicator is one or multiple plots that typically highlight the selected element in some way.
For example, an indicator could draw a line around the element.
The method should calculate whatever is needed for the indicator, e.g. the path of the outline, and update the respective indicator plot accordingly.

```julia
# no-eval
function Makie.update_indicator!(inspector::DataInspector, element::PlotElement{<:MyPlot}, pos)
    # calculate data
    x = element.xs
    y = element.ys
    path = Point3f[(x-5, y-5, 0), (x+5, y-5, 0), (x+5, y+5, 0), (x-5, y+5, 0), (x-5, y-5, 0)]

    # update indicator plot
    indicator = Makie.get_indicator_plot(inspector, Lines)
    Makie.update!(indicator, arg1 = path, visible = true)

    return indicator
end
```

`get_indicator_plot()` returns a plot of a given type that is cached in the `DataInspector` object.
This is to prevent constant deletion and recreation of plots.
For this to work the plot type needs to have a `construct_indicator_plot()` method:

```julia
# no-eval
function Makie.construct_indicator_plot(inspector::DataInspector, ::Type{<:Lines})
    a = inspector.indicator
    return lines!(
        inspector.parent, Point3d[], color = a.color,
        linewidth = a.linewidth, linestyle = a.linestyle,
        visible = false, inspectable = false, depth_shift = -1.0f-6,
        transformation = :nothing
    )
end
```

Note that `Lines`, `LineSegments` and `Scatter` already have definitions.
This system may change some more in the future if more flexibility is needed.

![Indicators of different plots](./images/inspector-indicators.png)




## ComputePipeline

### Nested ComputeGraphs [#5482](https://github.com/MakieOrg/Makie.jl/pull/5482), [#5620](https://github.com/MakieOrg/Makie.jl/pull/5620)

Compute graphs now support (virtual) nesting.
Nested nodes can be added to an existing graph by defining nesting paths:

```julia
# no-eval
graph = ComputeGraph()

add_input!(graph, :outer, :inner1, 1)
add_input!(graph, (:outer, :inner2), 2)
add_input!(graph.outer, :inner3, 3) # requires graph.outer to be accessible
```

These nodes can be accessed with:

```julia
# no-eval
graph.outer.inner1
graph[:outer][:inner1]
graph.outer[:inner1]
graph[Symbol("outer.inner1")]
```

The nested graph `graph.outer` can also be accessed.
This will create a temporary `ComputeGraphView`, encapsulating the nodes that are created under `:outer`.
Note that you can also create a view manually with `ComputeGraphView(graph, :outer)`.
If the `:outer` layer does not exist yet, the view will create it.

To use nested nodes in computations you can address them as mentioned above.
You can also address them with tuples, or create a computation relative to a nesting layer:

```julia
# no-eval
# grabs nested nodes and creates graph.outer.output
map!(graph, [graph.outer.inner1, (:outer, :inner2)], (:outer, :output))

# Symbol/Tuple paths relative to graph.outer. graph.other acts as absolute path
map!(graph.outer, [:inner1, graph.other], :output)
```

![Computation relative to a nesting layer](./images/nested-graph.png)


### Branching Evaluation [#5749](https://github.com/MakieOrg/Makie.jl/pull/5749)

With Observables you can evaluate one of a number of inputs based on a condition:

```julia
# no-eval
obs = map(selection_obs) do selection
    if selection == ...
        return input1[]
    elseif ...
        ...
    end
end
```

To make this possible with computations we added the `select!` function.
It comes in two flavors, an `ifelse`-like version picking one of two choices based on a bool node, and a indexing version which picks one of many choices based on an index node.

```julia
# no-eval
select!(graph, condition, true_choice, false_choice, output)
# completely equivalent to:
# map!(ifelse, graph, [condition, true_choice, false_choice], output)

select!(graph, index_node, options, output)
# faster version of:
# map!((i, args...) -> args[i], [index_node, options...], output)
```

![Only the selected branch is computed](./images/select-graph.png)


Note that resolving a node within a computation, i.e. calling `graph.x[]` within a `map!/register_computation!` callback can lead to state corruption.
As a result values may not travel down correctly when resolving dependent nodes and updating inputs may not mark nodes as outdated.

### Modification tools [#5852](https://github.com/MakieOrg/Makie.jl/pull/5852)

We added more tools for modifying compute graphs:

- `add_node!(graph, key[, value])` creates a dummy node that can be used as an input for computations before it has a parent computation. Note that it either needs a `value` or a parent computation to be resolvable.
- `disconnect!(graph)` disconnects the compute graph from all other graphs. This may leave behind dummy nodes.
- `set_type!(node, type)` initializes the type of a node. (Or overwrites it with `set_type!(node, type, true)`.) This can be useful to avoid the default type-pinning compute pipeline does.
- `modify_edge!(edge[; inputs, outputs, callback, ...])` replaces the inputs, outputs or the callback of an existing edge depending on the given keyword arguments. Note that it is possible to create loops with this which will break the compute graph. You can use `is_child_of(child, parent)` to check whether a change would create a loop.
- `replace_output!(edge, replacements...)` replaces outputs of an edge using `old => new` name pairs. This errors if a loop would be created by the replacements.
- `push_input!(edge, node)` adds a node to the inputs of an edge. This errors if a loop would be created.
- `delete_input!(edge, node)` removes the specified node from the inputs of an edge.
- `delete_output!(edge, node)` removes the specified node from the outputs of an edge.
- `delete!(edge)` removes an edge. Any previous edge output will become a dummy node as a result.
- `move!(graph, node)` moves the given node to the given compute graph.

![Effect of the modification tools on a graph](./images/modification-tools.png)


### (BREAKING) Controlling Update Propagation [#5754](https://github.com/MakieOrg/Makie.jl/pull/5754) [#5546](https://github.com/MakieOrg/Makie.jl/pull/5546)

Before 0.25 you could return `nothing` to mark outputs of a computation as unchanged.
This has been replaced by `skip_update` to free up `nothing` as a valid output.

We added the `ExplicitUpdate(value, rule)` wrapper as a way for edge callbacks to control the propagation of their outputs.

```julia
# no-eval
map!(graph, inputs, outputs) do arg1, arg2, arg3
    # Any dependent of output1 will run even if the value didn't change
    output1 = ExplicitUpdate(arg1, :force)
    # output2 will not trigger any dependent to run even if the value changed
    output2 = ExplicitUpdate(arg2, :deny)
    # Dependents will be triggered if the value changed (default case)
    output3 = ExplicitUpdate(arg3, :auto)
    return output1, output2, output3
end
```

![Which rule triggers dependent computations](./images/explicit-update.png)


Note that the `ExplicitUpdate` wrapper does not get removed automatically to allow dependents to propagate forced updates further.
You can use `unwrap_explicit_update` to remove the wrapper or just access `wrapped.data`.
ComputeGraph `Input`s now also have a `force_update` field that can be set to `true` directly, with `ComputePipeline.enable_forced_updates!(input)` or with `add_input!(..., force_update = true)`.

### Minor Changes

- `onany`, `map!` and `map` now allow up to 10 Observables before the first compute node. This should fix some issues with mixing Observables and compute nodes in those functions.
- Fixed some concurrency issues where multiple tasks could act on connected graphs, potentially overwriting each others state. This could cause updates/resolution to be delayed or lost.

## Rendering

Note that these changes are still somewhat experimental/WIP.
There might be more changes to render order in Makie 0.26 and the RenderGraph architecture may eventually merge with Mantle.jl.

### Render Order [#5708](https://github.com/MakieOrg/Makie.jl/pull/5708)

With the 0.25 release we reviewed our rendering code and pushed for more consistency across backends.
Many of these changes fix subtle differences that may not be noticeable unless you directly interact with scenes.
The rendering order can now be described with some simple pseudocode:

```julia
# no-eval
function draw(scene::Scene)
    if scene.clear
        draw_rect(scene.viewport[], scene.backgroundcolor[])
    end
    for plot in sort(scene.plots, by = depth, reverse = true)
        draw(plot)
    end
    for child in scene.children
        draw(child)
    end
    return
end
```

Rendering starts from the root of the scene tree.
If a scene has `clear = true` it will wipe the content in its viewport and replace it with its background color.
Then it will draw the plots contained in the scene, going back to front.
And finally it will recursively draw each of its child scenes.

Some notable changes:
- Plots now sort locally within a scene, rather than globally. As a result `translate!()` can no longer move a plot of one scene above a plot of a later drawn scene.
- `clear = true` now actually clears a region of the screen.
- Plots now have a `zorder_shift` attribute which affects plot sorting in backends. In W/GLMakie this can be used to treat some transparency related artifacts.
- Scenes now have a `zindex` by which they are sorted in `parent_scene.children`. This can be used to keep a scene above or below other scenes.

![Scenes are drawn in the order of the scene tree and zindex](./images/render-order.png)



### RenderGraph (GLMakie) [#4689](https://github.com/MakieOrg/Makie.jl/pull/4689)

The render graph is a largely internal change for GLMakie.
It abstracts the steps taken to render a figure/scene, i.e. scene clearing, plot rendering and running post processing steps.
The main goal is to make rendering more malleable, so that we can add more (potentially expensive) post processing steps that are not on by default and can be enabled and combined by users at will, without a combinatorial explosion in complexity.

The render graph is split up into two parts.
One deals with "global" screen rendering steps which run once per frame and affect the whole screen.
The other deals with rendering a scene, is defined and runs per scene.

![Default render graphs](./images/render-graph.png)


#### Screen Render Graph

The default screen render graph is

```julia
using Makie
Makie.default_screen_render_graph() # fxaa = false to exclude fxaa
```

The `RenderStage` represents some code that runs in GLMakie, typically on the GPU.
The code is implemented in the backend and matched by name.
The inputs and outputs define what a `RenderStage` reads from and writes to.
They are represented by textures in GLMakie, whose formats are derived from the `RenderGraph`.
The stages here represent:
- `ScreenClear`: Prepares the frame for a new render, mainly by wiping color data from the last frame
- `SceneProxy`: Acts as a stand-in for a scene `RenderGraph`. The inputs and output define which textures the screen render graph will share with scene render graphs. This is also represented by an iteration through scenes in the backend.
- `FXAA1` and `FXAA2`: Two steps that apply FXAA (anti-aliasing)
- `Display`: The final steps that copies the render to the display buffer

The screen render graph can be set in `display(fig, screen_render_graph = ...)` or `GLMakie.activate!(screen_render_graph = ...)`.

#### Scene Render Graph

The default scene render graph is

```julia
using Makie
Makie.default_render_graph() # ssao, oit can be enabled/disabled
```

It contains:
- `InputStage` and `OutputStage`: The counterparts to the `SceneProxy`. They define which inputs and outputs the scene render graph subscribes to. These must name-match the inputs and output of the `SceneProxy`. Not all inputs and outputs need to be used.
- `ZSort`: A CPU stage that sorts renderobjects (plots) associated with the current scene.
- `SceneClear`: Prepares the scene for rendering by clearing the depth buffer and potentially the color buffer.
- `Render`, `OIT Render`: Renders renderobjects (plots) that fit some filter conditions. (In this case plots are filtered based on `plot.transparency`)
- `OIT`: Resolves Order Independent Transparency. With the given connectivity, this only reads plots rendered by `OIT Render`.

The scene graph is saved in `scene.render_graph`.
It can be set through the global theme, e.g. `with_theme(render_graph = ...) do ... end` or by being passed to a `Scene(..., render_graph = ...)`.

Note that some settings related to post processing steps have moved into this render graph.
Specifically `scene.ssao::SSAO` has moved into `RenderStage(SSAO1)` and `RenderStage(SSAO2)`.
These are included with `Makie.default_render_graph(ssao = true)`.
The settings are saved in `stage.attributes`, where they can be changed.
The stages are reachable through `graph[:SSAO1]` or `graph.stages[index_of_stage]`.

![The same plot without and with SSAO in the scene render graph](./images/ssao.png)


## Smaller Fixes and Changes

### Infinite `barplot` [#5412](https://github.com/MakieOrg/Makie.jl/pull/5412)

Bars can now start at `-Inf`, i.e. extend infinitely.
This aims to improve log barplots, which previously had some cut-off point.

```julia
f = Figure(size = (800, 400))
ys = 2 .+ sin.(1:6)
barplot(f[1, 1], 1:6, ys, fillto = -Inf)

xs = [1, 2, 3, 1, 2, 3]
groups = [1, 1, 1, 2, 2, 2]
barplot(f[1, 2], xs, ys, stack = groups, color = groups, axis = (yscale = log10,))

hist(f[1, 3], sin.(1:100), axis = (yscale = log10,))
f
```

### Legend Visibility Toggles [#5209](https://github.com/MakieOrg/Makie.jl/pull/5209)

0.22.5 added functionality for toggling visibility of plots by clicking on their legend entries.
This broke in 0.24 for most recipe plots due to stricter updating requirements of compute graphs.
The problem was fixed in 0.25 by restructuring the related code.

If you implemented your own `LegendElement` type and added `plots` for this functionality you can now remove them again.
The plots are now tracked by `LegendEntry` instead, which Makie manages.

![Toggling recipe plots in a legend](./images/legend-toggle.mp4)


### Reactive Legends [#5672](https://github.com/MakieOrg/Makie.jl/pull/5672)

`Legend(..., axis)` now reacts to plots being added to or removed from the attached axis.


### Creating and Deleting Many Plots [#5899](https://github.com/MakieOrg/Makie.jl/pull/5899)

The time it takes to add plots to a scene, or to remove them, no longer grows quadratically with their number.
Measured before and after the pull request:

![Time to create and delete many plots](./images/performance.png)

### Vector Patterns in CairoMakie [#5582](https://github.com/MakieOrg/Makie.jl/pull/5582)

Line patterns like `color = Pattern('/')` are now drawn as vector graphics, so hatched figures stay sharp at any size:

```julia
using CairoMakie
CairoMakie.activate!()

patterns = [Pattern(c, linecolor = :black, backgroundcolor = bg) for (c, bg) in zip("/\\x-|", Makie.wong_colors())]
barplot(
    1:5, [3, 5, 2, 6, 4], color = patterns, strokewidth = 1.5,
    figure = (size = (600, 280),)
)
```

### More Changes

- The help text of plots now lists their arguments, shows an example and groups the attributes by topic. Try `?barplot` or `?BarPlot.fillto`. [#5389](https://github.com/MakieOrg/Makie.jl/pull/5389)
- Blocks which are hidden or covered no longer react to the mouse. `is_mouse_target(scene)` runs the same check in your own code. [#5702](https://github.com/MakieOrg/Makie.jl/pull/5702)
- `Axis` and `Colorbar` now use the compute graph internally. [#5546](https://github.com/MakieOrg/Makie.jl/pull/5546), [#5678](https://github.com/MakieOrg/Makie.jl/pull/5678)
- `Colorbar` shows units, dates and categories of the plot it belongs to, and now works with `ticks` and `tickformat` for categorical colors. [#5673](https://github.com/MakieOrg/Makie.jl/pull/5673)
- `SliderGrid` can arrange vertical sliders in columns with `horizontal = false`. [#5819](https://github.com/MakieOrg/Makie.jl/pull/5819)
- `scene.onplot` notifies you about plots being added to or removed from a scene. [#5672](https://github.com/MakieOrg/Makie.jl/pull/5672)
- `Textbox` can submit its content when it loses focus with `submit_on_defocus = true`, and `Menu` closes with Escape. [#5702](https://github.com/MakieOrg/Makie.jl/pull/5702)
- Scenes and blocks that are deleted or no longer used are now freed from memory. [#5702](https://github.com/MakieOrg/Makie.jl/pull/5702), [#5924](https://github.com/MakieOrg/Makie.jl/pull/5924)

### Other Breaking Changes

- `FFMPEG_jll` is no longer installed with Makie, because it includes GPL licensed libraries. Add it with `]add FFMPEG_jll` to use `record` or `VideoStream`, or set your own binary with `Makie.ffmpeg_path!(path)`. [#5587](https://github.com/MakieOrg/Makie.jl/pull/5587)
- `xlims!`, `ylims!`, `zlims!` and `limits!` no longer reverse an axis. Passing descending limits is an error now, use `xreversed = true` etc. instead. [#5638](https://github.com/MakieOrg/Makie.jl/pull/5638)
- `merge` and `merge!` for `Attributes` now follow the behavior of `Dict`, i.e. later arguments win. [#5332](https://github.com/MakieOrg/Makie.jl/pull/5332)
- `limits` in `Colorbar` is deprecated in favor of `colorrange`. [#5678](https://github.com/MakieOrg/Makie.jl/pull/5678)
- Callbacks of compute graph inputs only receive the value, i.e. `add_input!(value -> ..., graph, name, value)` instead of `(name, value) -> ...`. [#5571](https://github.com/MakieOrg/Makie.jl/pull/5571)
- Axis interactions which used to set `ax.targetlimits` should set `ax.localxlimits` and `ax.localylimits` instead, so that linked axes update too. [#5546](https://github.com/MakieOrg/Makie.jl/pull/5546)
- `plot.mesh[]` can contain quads and polygons since `mesh` no longer converts them to triangles. The triangulated faces are available as `plot.faces[]`. [#5727](https://github.com/MakieOrg/Makie.jl/pull/5727)
- SSAO is enabled through the render graph of a scene, as described above. [#4689](https://github.com/MakieOrg/Makie.jl/pull/4689)

The full list of changes is in the [changelog](https://github.com/MakieOrg/Makie.jl/blob/master/CHANGELOG.md).

## Pre 0.25 Changes

### Axis Hints [#5375](https://github.com/MakieOrg/Makie.jl/pull/5375)

We added a new interface function which provides default attributes to an axis, based on a plot.
It is used when the plot automatically generates an axis, i.e. with non-mutating calls like `scatter(...)`.

```julia
using CairoMakie

function Makie.preferred_axis_attributes(::Type{Axis}, plot::Stem)
    title = map(ps -> "Stem Plot ($(length(ps)) points)", plot[1])
    return (
        title = title,
        xlabel = "x values", ylabel = "y values",
        xgridstyle = :dot, ygridstyle = :dot,
        xgridcolor = (:blue, 0.4), ygridcolor = (:red, 0.4)
    )
end

# Attributes explicitly set with `axis = ...` take precedence
f, a, p = stem(range(0, 2pi, 100), sin, axis = (ylabel = "sin", ))
```

As exemplified, default attributes can be dynamic, reacting to arguments or attributes of the plot.
Note however that the plot is not fully initialized when `preferred_axis_attributes()` is called.
Specifically the plot is not yet connected to a scene and has not called `plot!(plot)` yet.

The default axis type is chosen by `preferred_axis_type` (previously `args_preferred_axis`).
This isn't new, but the method tree has been extended to include:
- `preferred_axis_type(::Plot)`
- `preferred_axis_type(::Plot, args...)`
- `preferred_axis_type(args...)`

### Recipe Projection

Some recipes need to transform their data into another space, for example to add pixel space offsets.
Doing this correctly is quite complicated due to all the different attributes and transformations that may influence the total transformation.
To simplify this process for recipes we added `register_projected_positions!()`.
It builds up all the relevant computations and reacts to all the relevant inputs.

```julia
f, a, p = scatter(Rect2f(0, 0, 1, 1))
register_projected_positions!(
    p, Point2f, # optional target type for the output
    input_name = :positions,
    output_name = :pixel_positions,
    input_space = :space, # :space refers to the space attribute dynamically
    output_space = :pixel,
)
text!(
    a, p.pixel_positions, text = string.(1:4), space = :pixel,
    align = (:center, :center),
    offset = [(10, 10), (-10, 10), (-10, -10), (10, -10)]
)
f
```

A similar function also exists for transforming 2D data space directions into pixel space rotations, e.g. for rotating markers or text.
This can be tricky because the rotations change when the aspect ratio is not 1 or if the transform function distorts space.
The relevant function for that is `register_projected_rotations_2d!()`.

![Rotations that follow the curve on screen](./images/projected-rotations.png)


### Date Tick Improvements

Axes with dates and times pick better ticks and no longer repeat the same information in every label ([#5159](https://github.com/MakieOrg/Makie.jl/pull/5159)).
The date is only shown where it changes, with the time on a separate line:

```julia
using CairoMakie, Dates
CairoMakie.activate!()

f = Figure(size = (700, 450))
ys = cumsum(sin.(1:12))
for (i, T) in enumerate([Month, Day, Hour, Second])
    times = DateTime(2025, 6, 30, 17, 54, 56) .+ T.(1:12)
    lines(f[i, 1], times, ys, axis = (yticklabelsvisible = false, yticksvisible = false))
    Label(f[i, 2], string(nameof(T)), rotation = pi / 2, font = :bold, tellheight = false)
end
f
```

You can also set ticks and formats yourself, e.g. `xticks = (dates, labels)` or `xtickformat = "e, d.m.yyyy"`.

### More From the 0.24 Releases

The 0.24 releases since the last blog post also added new recipes, for example `pathtext` ([#5596](https://github.com/MakieOrg/Makie.jl/pull/5596)), `tricontour` ([#5682](https://github.com/MakieOrg/Makie.jl/pull/5682)) and contour labels that stay in the visible part of the axis ([#5831](https://github.com/MakieOrg/Makie.jl/pull/5831)):

```julia
using CairoMakie
CairoMakie.activate!()

f = Figure(size = (900, 300))
xs = range(0, 2pi, 200)
curve = Point2f.(xs, sin.(xs))
ax = Axis(f[1, 1], title = "pathtext", limits = (nothing, (-2, 2)))
lines!(ax, curve, color = :gray70)
pathtext!(ax, curve, text = "text flowing along a curve", align = (:center, :bottom), offset = 5)

ps = [Point2f(sqrt(i) * cos(2.4i), sqrt(i) * sin(2.4i)) for i in 1:1500] ./ 20
z = [sin(3p[1]) * cos(3p[2]) for p in ps]
tricontour(f[1, 2], first.(ps), last.(ps), z, axis = (title = "tricontour",))
scatter!(ps, color = :gray80, markersize = 2)

grid = range(-3, 3, 100)
contour(f[1, 3], grid, grid, (x, y) -> x^2 + 2y^2 + x * y, labels = true, axis = (title = "contour labels",))
f
```

These are some of the other additions:

- `pathtext` can also label the arrows of an `annotation`. [#5596](https://github.com/MakieOrg/Makie.jl/pull/5596)
- `StageCamera` is a 3D camera with photographic settings, which lets you change angle and focal length without changing the size of your subject. [#5472](https://github.com/MakieOrg/Makie.jl/pull/5472)
- `Menu` can be searched by typing. [#5642](https://github.com/MakieOrg/Makie.jl/pull/5642)
- WGLMakie can replace widgets with native HTML elements with `WGLMakie.activate!(use_html_widgets = true)`. [#5285](https://github.com/MakieOrg/Makie.jl/pull/5285)
- GLMakie can render without a display server, e.g. on a cluster or in CI. [#5870](https://github.com/MakieOrg/Makie.jl/pull/5870)
- `record` can write `.mov` files with a transparent background. [#5764](https://github.com/MakieOrg/Makie.jl/pull/5764)
- Text in SVG and PDF files from CairoMakie can be selected and edited as a whole in vector graphics editors. [#5561](https://github.com/MakieOrg/Makie.jl/pull/5561)
- `Resampler` is 2-9x faster thanks to [FastInterpolations](https://github.com/ProjectTorreyPines/FastInterpolations.jl). [#5706](https://github.com/MakieOrg/Makie.jl/pull/5706)
- `datashader` updates 100 million points in 26 ms instead of 47 ms. [#5750](https://github.com/MakieOrg/Makie.jl/pull/5750)
- Units from DynamicQuantities.jl work the same way as those from Unitful.jl. [#5280](https://github.com/MakieOrg/Makie.jl/pull/5280)

