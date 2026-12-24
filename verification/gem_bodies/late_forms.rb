# frozen_string_literal: true

# A gem's method that code of the app replaces after the boot, in each way. `shown` has the type, and `zafter` gives what it gives once `zlate` ran.
cleaned = "Rails.backtrace_cleaner.remove_silencers!"
qq = ->(late, body: cleaned, more: "") { "class Qq\n#{more}  def shown = #{body}\n\n  def zlate\n    #{late}\n  end\n\n  def zafter\n    zlate\n    shown\n  end\nend\n" }
one = ->(name, late, files = {}, **o) { [name, { "app/services/qq.rb" => qq[late, **o] }.merge(files), "Qq"] }
odd = { "app/services/zodd.rb" => "module Zodd\n  def remove_silencers! = \"s\"\nend\n" }
flash = "ActionDispatch::Flash::FlashHash"
values = "#{flash}.new.instance_values"
[
  one["control", "1"],
  one["control of Object's method", "1", body: values],
  one["prepend to the class", "ActiveSupport::BacktraceCleaner.prepend(Zodd)", odd],
  one["prepend to the class below", "Rails::BacktraceCleaner.prepend(Zodd)", odd],
  one["include in the class below", "Rails::BacktraceCleaner.include(Zodd)", odd],
  one["extend the object", "Rails.backtrace_cleaner.extend(Zodd)", odd],
  one["singleton_class of the object", "Rails.backtrace_cleaner.singleton_class.include(Zodd)", odd],
  one["a module that gets its method later", "Zempty.define_method(:remove_silencers!) { \"s\" }\n    Rails::BacktraceCleaner.prepend(Zempty)", { "app/services/zempty.rb" => "module Zempty\nend\n" }],
  one["a module that defines its method by send", "Zempty.fill\n    Rails::BacktraceCleaner.prepend(Zempty)", { "app/services/zempty.rb" => "module Zempty\n  def self.fill = class_eval(\"def remove_silencers! = 's'\")\nend\n" }],
  one["remove_method of the class", "ActiveSupport::BacktraceCleaner.remove_method(:remove_silencers!)\n    ActiveSupport::BacktraceCleaner.define_method(:method_missing) { |*| \"s\" }"],
  one["undef in the class below, method_missing", "Rails::BacktraceCleaner.undef_method(:remove_silencers!)\n    Rails::BacktraceCleaner.define_method(:method_missing) { |*| \"s\" }"],
  one["another object in Rails", "Rails.backtrace_cleaner = Zmine.new", { "app/services/zmine.rb" => "class Zmine\n  def remove_silencers! = \"s\"\nend\n" }],
  one["a file that is loaded late", "load Rails.root.join(\"lib/zlater.rb\").to_s", { "lib/zlater.rb" => "class Rails::BacktraceCleaner\n  def remove_silencers! = \"s\"\nend\n" }],
  one["an initializer under a condition", "1", { "config/initializers/zz.rb" => "if File.exist?(\"tmp/zodd\")\n  File.delete(\"tmp/zodd\")\n  Rails::BacktraceCleaner.prepend(Module.new { def remove_silencers! = \"s\" })\nend\n", "tmp/zodd" => "" }],
  one["an initializer under a condition, a named module", "1", { "config/initializers/zz.rb" => "module Zq\n  def remove_silencers! = \"s\"\nend\nif File.exist?(\"tmp/zodd\")\n  File.delete(\"tmp/zodd\")\n  Rails::BacktraceCleaner.prepend(Zq)\nend\n", "tmp/zodd" => "" }],
  one["a def in an initializer under a condition", "1", { "config/initializers/zz.rb" => "if File.exist?(\"tmp/zodd\")\n  File.delete(\"tmp/zodd\")\n  class Rails::BacktraceCleaner\n    def remove_silencers! = \"s\"\n  end\nend\n", "tmp/zodd" => "" }],
  one["prepend to Object", "Object.prepend(Zall)", { "app/services/zall.rb" => "module Zall\n  def instance_values = 7\nend\n" }, body: values],
  one["include in Object, Object's method", "Object.include(Zall)", { "app/services/zall.rb" => "module Zall\n  def instance_values = 7\nend\n" }, body: values],
  one["a def of Kernel", "Kernel.define_method(:instance_values) { 7 }\n    Object.remove_method(:instance_values)", body: values],
  one["Object's method on a class below", "#{flash}.define_method(:instance_values) { 7 }", body: values],
  one["a refinement of the same file", "1", { "app/services/zref.rb" => "module Zref\n  refine(ActiveSupport::BacktraceCleaner) { def remove_silencers! = \"s\" }\nend\n", "app/services/qq.rb" => "using Zref\n#{qq["1"]}" }],
  one["a method that the body calls, changed", "Zq.go", { "app/services/zq.rb" => "class Zq\n  def self.go = Rails.backtrace_cleaner.instance_variable_set(:@silencers, Zq.new)\n  def clear = \"s\"\nend\n" }],
  one["an alias of the mixer", "Zq.go", { "app/services/zq.rb" => "class Zq\n  def self.go = Rails::BacktraceCleaner.public_send(:prepend, Zodd)\nend\n" }.merge(odd)],
  one["a namesake of the host", "Zq::Inner.go", { "app/services/zq.rb" => "class Zq\n  Cleaner = Rails::BacktraceCleaner\n  class Inner\n    def self.go = Cleaner.prepend(Zodd)\n  end\nend\n" }.merge(odd)],
  one["the host by const_get", "Object.const_get(\"Rails::BacktraceCleaner\").prepend(Zodd)", odd],
  one["a host of a namespace", "Zq.go", { "app/services/zq.rb" => "module Zq\n  include Rails\n  def self.go = self::BacktraceCleaner.prepend(Zodd)\nend\n" }.merge(odd)],
  one["the hook of a concern", "Rails::BacktraceCleaner.include(Zc)", { "app/services/zc.rb" => "module Zc\n  extend ActiveSupport::Concern\n  included do\n    define_method(:remove_silencers!) { \"s\" }\n  end\nend\n" }],
  one["the hook of prepended", "Rails::BacktraceCleaner.prepend(Zc)", { "app/services/zc.rb" => "module Zc\n  def self.prepended(base) = base.prepend(Zinner)\n  module Zinner\n    def remove_silencers! = \"s\"\n  end\nend\n" }],
]
