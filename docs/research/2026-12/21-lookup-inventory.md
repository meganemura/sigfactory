# Sharing source scans during dispatch checks

On 50a6797a, each closed member asks the same question about late mixins
before deciding which definitions could override its method. A source
snapshot suffices for that question. The exclusions still depend on the
member's owner, dependencies and receiver side. Sharing a filtered list
could hide a singleton override after processing an instance method.

I replayed one `Workspace#written_variables` pass with shipped contracts
and the saved partial Campfire boot (8a58768a, join-ctor snapshot), using 190 Ruby files.
TracePoint counted six late_mixins calls before and one after. Each
parses every file, so this removed 950 parses in that check. Calls to
Redefined.definitions fell from six to zero because a late mixin
already supplied the first location. Redefined.read has a cache, so
six calls do not imply six analyses. The sorted result including all
locations was identical. This measures local work only. Expected
coverage delta is zero. No new typing premise or proof is claimed.

Replay from a booted app with this checkout on the Ruby load path.

```ruby
require "sigfactory"
require "sigfactory/workspace"
facts = Sigfactory::Facts.load(".sigfactory/facts.json")
paths = Dir.glob("{app,lib}/**/*.rb")
workspace = Sigfactory::Workspace.new(Dir.pwd)
counts = Hash.new(0)
trace = TracePoint.new(:call) do |event|
  counts[event.method_id] += 1 if %i[late_mixins definitions].include?(event.method_id)
end
trace.enable { p workspace.send(:written_variables, paths, facts).sort }
p counts
```

The regression fixture changes the source between calls on one workspace.
Keep the inventory local to each pass. Further reuse across changes would
need explicit invalidation.
