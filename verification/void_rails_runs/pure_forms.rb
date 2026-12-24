# frozen_string_literal: true

# Places that read what a job's `perform` or a channel's action gives, by Rails' own ways, asked of
# the pure class. From a checkout with the rule: bundle exec ruby -Ilib pure_forms.rb
# A form is right where the method is not void. `types` is what the checker says of a receiver.
require "sigfactory"
require "sigfactory/void_results"
V = Sigfactory::VoidResults
HOLDS = { "::ShopJob" => [V::JOB], "::OtherJob" => [V::JOB], "::ShopChannel" => [V::CHANNEL], "::Link" => [], "::Order" => [V::RECORD] }.freeze
JOB = "class ShopJob\n  def perform(*) = tick\n%s\nend\n"
CHANNEL = "class ShopChannel\n  def present = tick\n%s\nend\n"

def void?(kind, inside, others, types)
  text = format(kind == :job ? JOB : CHANNEL, inside)
  asked = V::Asked.new(owner: kind == :job ? "::ShopJob" : "::ShopChannel", name: kind == :job ? "perform" : "present", singleton: false, places: [["a.rb", 2]], hidden: false, action: true,
    through: kind == :job ? V::RUNS_JOB : V::RUNS_CHANNEL, arounds: [])
  reader = V.new({ "a.rb" => text, "b.rb" => others }, {}, [], ->(name, above) { HOLDS.fetch(name, []).include?(above) }, types, classes: %w[ShopJob OtherJob ShopChannel Link Order])
  reader.dropped([asked], ->(one, other) { one == other }).any?
end

RIGHT = [
  [:job, "nothing reads it", "", "class Go\n  def go = ShopJob.perform_later(1)\nend", {}],
  [:channel, "nothing reads it", "", "", {}]
].freeze
READ = [
  [:job, "perform_now of a constant", "", "class Go\n  def go = ShopJob.perform_now(1).to_s\nend", {}],
  [:job, "a job with options, no type", "", "class Go\n  def go = ShopJob.set(queue: :low).perform_now(1).to_s\nend", {}],
  [:job, "a job with options, typed by a signature", "", "class Go\n  def go = ShopJob.set(queue: :low).perform_now(1).to_s\nend", { ["b.rb", 2, "perform_now"] => ["::ActiveJob::ConfiguredJob"] }],
  [:job, "a job with options, untyped to the checker", "", "class Go\n  def go = ShopJob.set(queue: :low).perform_now(1).to_s\nend", { ["b.rb", 2, "perform_now"] => ["untyped"] }],
  [:job, "a job handed in, untyped to the checker", "", "class Go\n  def go(job) = job.perform_now.to_s\nend", { ["b.rb", 2, "perform_now"] => ["untyped"] }],
  [:job, "a class handed in, untyped to the checker", "", "class Go\n  def go(kind) = kind.perform_now(1).to_s\nend", { ["b.rb", 2, "perform_now"] => ["untyped"] }],
  [:job, "a class handed in, typed as a class", "", "class Go\n  def go(kind) = kind.perform_now(1).to_s\nend", { ["b.rb", 2, "perform_now"] => ["::Class"] }],
  [:job, "around_perform with a block", "  around_perform { |job, block| say(block.call) }", "", {}],
  [:job, "around_perform of another class's text", "", "class Boot\n  def self.start = ActiveJob::Base.around_perform { |job, block| say(block.call) }\nend", {}],
  [:job, "around_perform on the class, from a module's method", "", "module Timing\n  def self.on(kind)\n    kind.around_perform { |job, block| say(block.call) }\n  end\nend", {}],
  [:job, "set_callback around perform", "  set_callback(:perform, :around) { |job, block| say(block.call) }", "", {}],
  [:job, "set_callback around perform, by a name", "  set_callback :perform, :around, :timed\n  def timed\n    given = yield\n    say(given)\n  end", "", {}],
  [:job, "set_callback around perform on the base", "", "ActiveJob::Base.set_callback(:perform, :around) { |job, block| say(block.call) }", {}],
  [:job, "set_callback around execute", "", "ActiveJob::Callbacks.set_callback(:execute, :around) { |_, block| say(block.call) }", {}],
  [:job, "a module made in a file, prepended", "", "module Boot\n  ActiveJob::Base.prepend(Module.new { def perform_now = say(super) })\nend", {}],
  [:job, "run_callbacks written out", "  def again = say(run_callbacks(:perform) { perform })", "", {}],
  [:channel, "perform_action", "", "class Go\n  def go(channel) = say(channel.perform_action({}))\nend", {}],
  [:channel, "execute_command of the subscriptions", "", "class Go\n  def go(link) = say(link.subscriptions.execute_command({ \"command\" => \"message\" }))\nend", {}],
  [:channel, "handle_channel_command of the connection", "", "class Go\n  def go(link) = say(link.handle_channel_command({ \"command\" => \"message\" }))\nend", {}],
  [:channel, "around_command of the connection", "", "class Link\n  around_command { |link, block| say(block.call) }\nend", {}],
  [:channel, "around_command by a name", "", "class Link\n  around_command :timed\n  def timed\n    given = yield\n    say(given)\n  end\nend", {}],
  [:channel, "an override of execute_command", "", "module Loud\n  def execute_command(data) = say(super)\nend\nActionCable::Connection::Subscriptions.prepend(Loud)", {}],
  [:channel, "an override of the subscriptions' perform_action", "", "module Loud\n  def perform_action(data) = say(super)\nend\nActionCable::Connection::Subscriptions.prepend(Loud)", {}],
  [:channel, "a singleton's own", "", "class Go\n  def go(channel) = channel.define_singleton_method(:present) { super().to_s }\nend", {}]
].freeze
RIGHT.each { |kind, name, inside, others, types| puts "#{void?(kind, inside, others, types) ? "void     " : "UNTYPED  "} right, #{kind}: #{name}" }
READ.each { |kind, name, inside, others, types| puts "#{void?(kind, inside, others, types) ? "VOID     " : "untyped  "} #{kind}: #{name}" }
