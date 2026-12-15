# Makie 0.25

## Complex Recipes/Block Recipes

Plot recipes allow you to define a new plot as a combination of other .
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

Adding a type annotation to an attribute causes the attribute to be passed to `BlockAttributeConvert{TargetType}()(value)`, after which it must be of the given type.
If the target type is not already handled by Makie and requires a conversion, a new method of `(::Makie.BlockAttributeConvert{TargetType})(value)` needs to be implemented.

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



## Dim Converts

### General

Dim converts are Makie's system for handling dates and time, units, categorical data and other data that needs to synchronize across plots.
Up until 0.25, this only worked with `x, y` and `x, y, z` data, meaning data where each plot argument represents one dimension and either 2 or 3 were present.
The system has now been expanded to also allow point-like data, different argument orders (e.g. `y, x`), arguments that are not dimensional (e.g. the matrix passed to image) as well as multiple arguments acting in the same dimension.
As a result almost every plot now works with dim converts.

```julia
using CairoMakie
using Makie.Unitful

cow = rotr90(Makie.loadasset("cow.png"))
f,a,p = image(0u"s" .. 10u"s", 0u"m" .. 10u"m", cow)
scatter!(
    a, [(3.4u"s", 6u"m"), (6.5u"s", 5.9u"m")],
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
You can use `x_unit_in_ticklabel` (etc.) to toggle units (or Dates, Categorical values) appearing in ticklabels, `x_unit_in_label` (etc.) to toggle them in axis labels, `xlabel_suffix` (etc.) to set a formatter for units in axis labels and use `use_short_x_units` to toggle between abbreviations ("s") and full names ("Second") in axis labels.

To make dim converts compatible with all the different argument structures recipes may have we added two new interface functions: `Makie.argument_dims()` and `Makie.argument_dim_kwargs()`.
The first allows you to map arguments to the dimensions they should convert with.
The second allows you to mark attributes to be passed to `argument_dims()` as keyword arguments, so they can be included in that decision.

```julia
# If MyPlot is called with two arguments, they are dimension 1 and 2
Makie.argument_dims(::MyPlot, x, y) = (1, 2)

# A vector of points has an inner set of dimensions
Makie.argument_dims(::MyPlot, ps::Vector{<:Point{N}}) where {N} = (1:N,)

# If the first argument is a function it should not be dim converted
Makie.argument_dims(::MyPlot, f::Function, x) = (0, 1)

# The last argument acts in the x or y dimension depending on "direction"
Makie.argument_dim_kwargs(::MyPlot) = (:direction,)
function Makie.argument_dims(::MyPlot, x, y, w; direction)
    return (1, 2, ifelse(direction == :x, 1, 2))
end
```

Note that the default `argument_dims` can already handle point-like data and x, y(, z) data.
If included via `argument_dim_kwargs` it will also handle `direction` and `orientation`.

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
    # Or: `Makie.filtered_attributes(Scater, exclude/allow = ...)
end
```

Note that blocks now always insert a few layouting related attributes via `Makie.mixin_block_layout_attributes()...`.
If these aren't changed (added with a different value or docstring) they can be omitted.

The refactor also touched the initialization of Plot and Block attributes.
There may be some subtle changes here due to bugs/unclear behavior.
They now prioritize different sources consistently, in the following order:

1. Keyword Arguments
2. Attribute passthrough (e.g. `attr` in `plot!(parent, attr, args...; kwargs...))
3. Theme overwrites, i.e. `theme[Plot/Block type][attribute name]`
4. Defaults from `DocumentedAttributes`
   1. If the entry inherits, use `theme[theme_key]`, otherwise the value
   2. If the entry can't inherit, use the `fallback`

### Attribute Deprecations [#5903](https://github.com/MakieOrg/Makie.jl/pull/5903)

You can now use `@deprecate old new` within `@recipe`, `@DocumentedAttributes` or the `@attributes` section of `@Block` to mark an attribute as deprecated.
The `new` attribute needs to be defined normally.
The `old` one can be defined and will default to the value of the new attribute.
A custom deprecation warning can be added with a string above the `@deprecate` expression, just like a docstring for normal attributes.
When creating a plot or Block, both the new and old attributes are added as inputs.
They content is then merged such that the most recently updated value is available in `attr.new`.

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

!!! note
    The old `@recipe .... do scene ... end` style of recipes now translates `Attributes()` to `@attributes` blocks.
    The newer `@recipe ... begin ... end` style does not, and instead continues to treats them as values.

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
        b = get_theme(scene, :markercolor)
    )
end
```

are now marked as deprecated.
The `@recipe ... begin ... end` style (Makie 0.21+) should be used instead.
The translation should be relatively straight forward:
- the outer most `Attributes()` call is dropped
- `get_theme(scene, :key)` translates to `@inherit :key`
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
- `inspector_label` can now be a plain `String` or `Vector{String}` do define a label per plot or per plot element (e.g. marker)
- the callback version of `inspector_label` is now called with `(::Makie.PlotElement, ::Point)`
- `DataInspector` is now per scene rather than global, meaning that `DataInspector(axis)` only considers the plots in the axis.
- persistent tooltips have been added
- `inspector_hover` and `inspector_clear` have been removed
- `DataInspector` attributes have been reorganized into a nested ComputeGraph. For example, `inspector.attributes.indicator_color` is now available as `inspector.attributes.indicator.color` or more simply `inspector.indicator.color`. The tooltip is now also more style-able as more of its attributes are available under `inspector.tooltip.[...]`.

### Extension

The extension interface of DataInspector has changed more drastically.
Previously if you wanted a specialized tooltip for a recipe you needed to implement a `show_data()` method.
Given the picked primitive plot, it should figure out the position of the tooltip, the displayed label, update the tooltip and optionally manage indicator plots.
After the rework this functionality has been broken up into multiple components/methods.
This means that if you just want to change the default label you no longer have to implement everything else as well.

#### Accessors

The first function of the new interface is `Makie.get_accessor(plot, idx, plot_stack)` which should produce an `Makie.AbstractElementAccessor`.
These accessors abstract the element of the plot that has been picked, i.e. the element the cursor is hovering.
This can be, for example, an `Makie.IndexedAccessor{1}` referring to the n-th marker of a scatter plot, or an `Makie.InterpolatedAccessor{2}` referring to an interpolated point on a surface plot.
When a recipe has a different data format from its child plots, i.e. a different number of data points (e.g. errorbars), a different dimensionality (e.g. spy) or different interpolation behavior (e.g. barplot), it should add a method here.

The arguments of the `get_accessor` function are the `plot` for which the accessor should be produced, the `idx` of the underlying `pick` call and the `plot_stack` containing a trace down to the plot returned by `pick`.
When you need to extend this method, you can usually transform the results of the child plot types.

```julia
function Makie.get_accessor(plot::MyPlot, idx, plot_stack::Tuple{<:ChildPlotType, Vararg{Plot}})
    accessor = Makie.get_accessor(first(plot_stack), idx, Base.tail(plot_stack))
    # grab the indices (and interpolation information) and adjust them to fit
    # your plot type
    return Makie.IndexedAccessor(my_idx, my_size)
end
```

#### Tooltip Positions

The second function you can extend is `get_tooltip_position(element::PlotElement{<:PlotType})`.
It is responsible for extracting the position of the tooltip from a plot.
To do this it gets a `PlotElement` which bundles the accessor with the (top level) plot.
When accessing plot attributes or arguments from a PlotElement, the index/interpolation it includes is automatically applied.

This method typically needs to implemented when a specialized `get_accessor` is implemented, or if the tooltip should moved from its default position.
Since the `PlotElement` automates picking the correct (interpolated) element, this method usually just grabs a few values and combines them.
For example:

```julia
function Makie.get_tooltip_position(element::PlotElement{<:MyPlot})
    x = element.xs
    y = element.ys
    flip = element.direction === :x
    return ifelse(flip, Point(y, x), Point(x, y))
end
```

Note that these methods should not be defined recursively.
Doing so may cause the tooltip to use the wrong transformations.

#### Tooltip Labels

The (default) tooltip labels are similarly generated from a `PlotElement` using `get_default_tooltip_label(element, pos)`, where `pos` is the tooltip position from above.
This method can return either data to be transformed into a string, or a string itself.

```julia
Makie.get_default_tooltip_label(element::PlotElement{<:MyPlot}, pos) = element.ys
```

You can also overwrite `get_default_tooltip_label(formatter, element, pos)` if you want to avoid or directly use the string formatter.

```julia
function Makie.get_default_tooltip_label(formatter, element::PlotElement{<:MyPlot}, pos)
    return "Count " * Makie.apply_tooltip_format(formatter, element.ys)
end
```

These functions will be skipped if `inspector_label` is set for the plot.

#### Indicators

To add indicators to a DataInspector tooltip `update_indicator!(inspector::DataInspector, element::PlotElement, position)` should be implemented.
An indicator is one or multiple plots that typically highlight the selected element in some way.
For example, an indicator could draw a line around the element.
The method should calculate whatever is needed for the indicator, e.g. the path of the outline, and update the respective indicator plot accordingly.

```julia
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
function construct_indicator_plot(inspector::DataInspector, ::Type{<:Lines})
    a = inspector.indicator_attributes
    return lines!(
        inspector.parent, Point3d[], color = a.color,
        linewidth = a.linewidth, linestyle = a.linestyle,
        visible = false, inspectable = false, depth_shift = -1.0f-6
    )
end
```

Note that `Lines`, `LineSegments` and `Scatter` already have definitions.
This system may change some more in the future if more flexibility is needed.



## ComputePipeline

### Nested ComputeGraphs [#5482](https://github.com/MakieOrg/Makie.jl/pull/5482), [#5620](https://github.com/MakieOrg/Makie.jl/pull/5620)

Compute graphs now support (virtual) nesting.
Nested nodes can be to an existing graph by defining nesting paths:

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

Note that resolving a node within a computation, i.e. calling `graph.x[]` within a `map!/register_computation!` callback can lead to state corruption.
As a result values may not travel down correctly when resolving dependent nodes and updating inputs may not mark nodes as outdated.

### Modification tools [#5852](https://github.com/MakieOrg/Makie.jl/pull/5852)

We added more tools for modifying compute graphs:

- `add_node!(graph, key[, value])` creates a dummy node that can be used as an input for computations before it has a parent computation. Note that it either needs a `value` or a parent computation to be resolvable.
- `disconnect!(graph)` disconnects the compute graph from all other graphs. This may leave behind dummy nodes.
- `set_type!(graph, key, type)` initializes the type of a node. (Or overwrites it with `force = true`.) This can be useful to avoid the default type-pinning compute pipeline does.
- `modify_edge!(edge[; inputs, outputs, callback, ...])` replaces the inputs, outputs or the callback of an existing edge depending on the given keyword arguments. Note that it is possible to create loops with this which will break the compute graph. You can use `is_child_of(child, parent)` to check whether a change would create a loop.
- `replace_output!(edge, replacements...)` replaces outputs of an edge using `old => new` name pairs. This errors if a loop would be created by the replacements.
- `push_input!(edge, node)` adds a node to the inputs of an edge. This errors if a loop would be created.
- `delete_input!(edge, node)` removes the specified node from the inputs of an edge.
- `delete_output!(edge, node)` removes the specified node from the outputs of an edge.
- `delete!(edge)` removes an edge. Any previous edge output will becomes a dummy node as a result.
- `move!(graph, node)` moves the given node to the given compute graph.

### (BREAKING) Controlling Update Propagation [#5754](https://github.com/MakieOrg/Makie.jl/pull/5754) [#5546](https://github.com/MakieOrg/Makie.jl/pull/5546)

Before 0.25 you could return `nothing` to mark outputs of a computation as unchanged.
This has been replaced by `skip_update` to free up `nothing` as a valid output.

We added the `ExplicitUpdate(value, rule)` wrapper as a way for edge callbacks to control the propagation of their outputs.

```julia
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

Note that the `ExplicitUpdate` wrapper does not get removed automatically to allow dependents to propagate forced updates further.
You can use `unwrap_explicit_update` to remove the wrapper or just access `wrapped.data`.
ComputeGraph `Input`s now also have a `force_update` field that can be set to `true` directly, with `ComputePipeline.enabke_forced_updates!(input)` or with `add_input!(..., force_update = true)`.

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
- Scenes now have a `zindex` by which they are sorted in `parent_scene.children`. This can be used to keep a scene on above or below other scenes.


### RenderGraph (GLMakie) [#4689](https://github.com/MakieOrg/Makie.jl/pull/4689)

The render graph is a largely internal change for GLMakie.
It abstracts the steps taken to render a figure/scene, i.e. scene clearing, plot rendering and running post processing steps.
The main goal is to make rendering more malleable, so that we can add more (potentially expensive) post processing steps that are not on by default and can be enabled and combined by users at will, without a combinatorial explosion in complexity.

The render graph is split up into two parts.
One deals with "global" screen rendering steps which run once per frame and affect the whole screen.
The other deals with rendering a scene, is defined and runs per scene.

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

The screen render graph can set in `display(fig, screen_render_graph = ...)` or `GLMakie.activate!(screen_render_graph = ...)`.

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

### Reactive Legends [#5672](https://github.com/MakieOrg/Makie.jl/pull/5672)

`Legend(..., axis)` now reacts to plots being added to or removed from the attached axis.


## Pre 0.25 Changes

### Axis Hints [#5375](https://github.com/MakieOrg/Makie.jl/pull/5375)

We added a new interface function which provides default attributes to an axis, based on a plot.
It is used when the plot automatically generates an axis, i.e. with non-mutating calls like `scatter(...)`.

```julia
using CairoMakie

function Makie.preferred_axis_attributes(plot::Stem, ::Type{<:Axis})
    title = map(ps -> "Scatter Plot ($(length(ps)) points)", plot[1])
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

The default axis type is chosen by `args_preferred_axis` (or `preferred_axis_type`).
This isn't new, but the method tree has been extended to include:
- `args_preferred_axis(::Plot)`
- `args_preferred_axis(::Plot, args...)`
- `args_preferred_axis(args...)`

### Recipe Projection

Some recipes need to transform their data into another space, for example to add a pixel space offsets.
Doing this correctly is quite complicated due to all the different attributes and transformations that may influence the total transformation.
To simplify this process for recipes we added `register_projected_position!()`.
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

### Date Tick Improvements