# Can observed job and mailer calls bound entry arguments?

**Decision: drop caller-based narrowing at entry.** With the evidence
available at dcb9c7e3 no parameterized implementation in the inventory
has a complete set of argument vectors. This gives a structural upper
bound of zero additional checker-typed calls from this rule alone.

| App | Revision | Job bodies | Mailer actions | Formal slots | Certifiable slots | Additional typed calls |
|---|---|---:|---:|---:|---:|---:|
| CodeTriage | b1041cb | 8 | 6 | 32 | 0 | 0 |
| Writebook | 45422f2 | 0 | 0 | 0 | 0 | 0 |
| Campfire | 8a58768 | 7 | 3 | 14 | 0 | 0 |
| Lobsters | 264d589 | 12 | 8 | 27 | 0 | 0 |

The earlier closed-world estimate added 38 and 120 typed calls in
CodeTriage and Lobsters respectively with 13 new error calls. It assumes
the producers are known. No such assumption was used here. The zeros
follow from no admissible signature changes, without a new Targets run.

## Why the evidence fails

See JobEntry.closed and JobEntry.read in verification/lean/JobEntry.lean
at 4c15b880. A single relevant unknown argument vector blocks closure.
The positive result covers iteration over a sole positional rest parameter
under complete entry, delivery and snapshot premises. It gives no general
public signature theorem for keyword or fixed parameters.

All the counted definitions expose ordinary Ruby instance entry. A direct
call can supply a different object in each slot including an optional
keyword or a rest element. Even an exception later in the body does not
constrain that entry. Direct perform bypasses around_perform conversion
of identifiers. A direct mailer action need not use a delivery job.
Queue history, retry payloads and inherited implementations add further
obligations. A default value only covers omission. A rest array alone
cannot justify a specific element type.

Replaying verification/metrics/job_entry_probe.rb at 4c15b880 on Active
Job 8.1.4.1 gave four entries to the base implementation out of five.
The inherited immediate call still reached it when its argument was 7.
The control below also exercises a direct action on Action Mailer 8.1.4.1.
It does not execute application bodies or deliver mail.

## Reproduction

Run the Ruby block below with the four pinned checkout roots as arguments.
Count public parameterized definitions once per body, with one slot per
named formal including rest. The scan targets the class layouts at these
revisions. Inspect app and lib for additional subclasses, visibility
changes and generated actions before reusing it. It cannot establish
closure by absence of other callers. Revisit if a runtime-enforced
contract constrains every entry or a guard bounds a particular later read.

```ruby
require 'prism'
require 'active_support/all'
require 'active_job'
require 'action_mailer'
ActiveJob::Base.logger = nil
class BaseJob < ActiveJob::Base
  self.queue_adapter = :inline
  SEEN = []
  def perform(arg) = SEEN << arg.class
end
class ChildJob < BaseJob; end
BaseJob.perform_later("queued")
ChildJob.perform_now(7)
raise unless BaseJob::SEEN == [String,Integer]
class ExampleMailer < ActionMailer::Base
  def notify(arg) = arg.class
end
raise unless ExampleMailer.action_methods.include?('notify')
raise unless ExampleMailer.new.notify(7) == Integer
ARGV.each do |root|
  counts = Hash.new(0)
  Dir.glob("#{root}/app/{jobs,mailers}/**/*.rb").sort.each do |path|
    parsed = Prism.parse_file(path)
    raise path unless parsed.success?
    kind = path.include?('/jobs/') ? :job : :mailer
    parsed.value.statements.body.grep(Prism::ClassNode).each do |klass|
      next unless klass.body
      visible = true
      klass.body.body.each do |node|
        if node.is_a?(Prism::CallNode) && [:public,:private,:protected].include?(node.name)
          visible = node.name == :public unless node.arguments
        end
        next unless node.is_a?(Prism::DefNode) && !node.receiver && visible
        next if kind == :job && node.name != :perform
        next unless (params = node.parameters)
        ps = params.compact_child_nodes
        raise if ps.any? { |p| !p.respond_to?(:name) }
        counts[kind] += 1
        counts[:slots] += ps.size
        puts [klass.constant_path.slice,node.name,ps.map(&:name).join(",")].join(" ")
      end
    end
  end
  puts "#{File.basename(root)} #{counts}"
end
```
