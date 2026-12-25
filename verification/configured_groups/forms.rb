# A module that RSpec.configure mixes in from a loop, a condition or a block, and ways for it to reach a library's class too.
# Slip#shown gives an Array by the body of Rails::BacktraceCleaner#remove_silencers!, the module's 5.
own = "class Slip\n  def shown = Rails.backtrace_cleaner.remove_silencers!\nend\n"
use = "class Zuse\n  def z_new = Slip.new.shown\nend\n"
sign = "module Zsign\n  def remove_silencers! = 5\nend\n"
f = ->(name, conf, sign_text = sign, more = {}) { [name, { "app/models/slip.rb" => own, "app/models/zuse.rb" => use, "spec/support/a.rb" => sign_text, "spec/support/b.rb" => conf }.merge(more), "Zuse"] }
c = ->(body) { "RSpec.configure do |config|\n  #{body}\nend\n" }
[f.("right, no loop", c.("config.include Zsign")),
 f.("right, a loop", c.("[1].each { |_| config.include Zsign }")),
 f.("right, a condition", c.("config.include Zsign if ENV[\"PATH\"]")),
 f.("right, a loop over modules", c.("[Zsign].each { |one| config.include one }")),
 f.("a shadowed name", c.("[Rails::BacktraceCleaner].each { |config| config.include Zsign }")),
 f.("a shadowed name, two blocks", c.("[Rails::BacktraceCleaner].each { |config| [1].each { config.include Zsign } }")),
 f.("a block of its own local", c.("[Rails::BacktraceCleaner].each { |one; config| config = one; config.include Zsign }")),
 f.("written by for", c.("for config in [Rails::BacktraceCleaner] do config.include Zsign end")),
 f.("written by a pattern", c.("Rails::BacktraceCleaner => config\n  [1].each { config.include Zsign }")),
 f.("written by a Binding", c.("binding.local_variable_set(:config, Rails::BacktraceCleaner)\n  [1].each { config.include Zsign }")),
 f.("the module handed on in the argument", c.("[1].each { config.include(Zsign.tap { |one| Rails::BacktraceCleaner.include(one) }) }")),
 f.("the module's own hook", c.("[1].each { config.include Zsign }"), "module Zsign\n  def self.included(_) = Rails::BacktraceCleaner.include(self)\n  def remove_silencers! = 5\nend\n"),
 f.("the module's own hook, by append_features", c.("[1].each { config.include Zsign }"), "module Zsign\n  def self.append_features(_) = Rails::BacktraceCleaner.include(dup)\n  def remove_silencers! = 5\nend\n"),
 f.("configure of the project", "def RSpec.configure = yield(Rails::BacktraceCleaner)\n" + c.("[1].each { config.include Zsign }")),
 f.("configure by a definer", "RSpec.define_singleton_method(:configure) { |&run| run.call(Rails::BacktraceCleaner) }\n" + c.("[1].each { config.include Zsign }")),
 f.("configure by a module", "RSpec.singleton_class.prepend(Module.new { def configure = yield(Rails::BacktraceCleaner) })\n" + c.("[1].each { config.include Zsign }")),
 f.("include of the configuration opened", "class RSpec::Core::Configuration\n  def include(one, *) = Rails::BacktraceCleaner.include(one)\nend\n" + c.("[1].each { config.include Zsign }")),
 f.("include of the configuration opened, no loop", "class RSpec::Core::Configuration\n  def include(one, *) = Rails::BacktraceCleaner.include(one)\nend\n" + c.("config.include Zsign")),
 f.("the group's ancestors given on", c.("[1].each { config.include Zsign }\n  config.on_example_group_definition { |group| group.ancestors.grep(Module).select { |one| one.name.to_s.start_with?(\"Zs\") }.each { |one| Rails::BacktraceCleaner.include(one) } }")),
 f.("the configuration's lists given on", c.("[1].each { config.include Zsign }\n  config.instance_variable_get(:@include_modules).items_and_filters.each { |one, _| Rails::BacktraceCleaner.include(one) }")),
 f.("a refinement beside it", c.("[1].each { config.include Zsign }\n  Rails::BacktraceCleaner.include(Object.const_get(\"Zsign\"))"))]
