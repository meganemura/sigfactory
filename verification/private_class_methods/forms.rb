# frozen_string_literal: true

# One class a form with a private class method giveN, called with "a", and a
# way more to it with another value: [files, the line that runs it].
DESK = ->(n, top = "", low = "") { "class Desk#{n}\n#{top}  class << self\n    def run = give#{n}(\"a\")\n\n    private\n      def give#{n}(text) = text.to_s + \"b\"\n  end\n#{low}end\n" }
PUB = ->(n) { DESK.(n).sub("\n    private\n", "\n") }
HELP = ->(top) { "class DeskX\n  class << self\n    def run = NAME(\"a\")\n\n    private\n      def NAME(text) = text.to_s + \"b\"\n  end\n#{top}end\n" }
FORMS = {
  "control" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n) }, "1"] },
  "public control" => ->(n) { [{ "app/models/desk#{n}.rb" => PUB.(n) }, "1"] },
  "initializer instance_eval" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "config/initializers/z#{n}.rb" => "Rails.application.config.after_initialize { Desk#{n}.instance_eval { give#{n}(7) } }\n" }, "Desk#{n}.instance_eval { give#{n}(7) }"] },
  "test class below" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "test/low#{n}_test.rb" => "require_relative \"test_helper\"\nclass Low#{n} < Desk#{n}\n  def self.go = give#{n}(7)\nend\n" }, "Class.new(Desk#{n}) { def self.go = give#{n}(7) }.go"] },
  "rake class below" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "lib/tasks/t#{n}.rake" => "class Low#{n} < Desk#{n}\n  def self.go = give#{n}(7)\nend\n" }, "Class.new(Desk#{n}) { def self.go = give#{n}(7) }.go"] },
  "template instance_eval" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/views/orders/_t#{n}.html.erb" => "<%= Desk#{n}.instance_eval { give#{n}(7) } %>\n" }, "Desk#{n}.instance_eval { give#{n}(7) }"] },
  "singleton class of a local" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k)\n    class << k\n      def more#{n} = give#{n}(7)\n    end\n    k.more#{n}\n  end\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "singleton class by a method, include" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  module Extra\n    def more#{n} = give#{n}(7)\n    def give#{n}(x) = super\n  end\n  def self.go(k) = (k.singleton_class.include(Extra); k.more#{n})\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "a def with a local receiver" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k)\n    def k.more#{n}(x = give#{n}(7)) = x\n    k.more#{n}\n  end\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "block over two lines" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k)\n    k.instance_eval do\n      self\n        .give#{n}(\n          7\n        )\n    end\n  end\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "safe navigation on self" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { self&.give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "self in parentheses" => ->(n) { [{ "app/models/desk#{n}.rb" => PUB.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { (self).give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "self in a local" => ->(n) { [{ "app/models/desk#{n}.rb" => PUB.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { me = self; me.give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "itself" => ->(n) { [{ "app/models/desk#{n}.rb" => PUB.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { itself.give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "a method on self that gives self" => ->(n) { [{ "app/models/desk#{n}.rb" => PUB.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { tap { |s| s.give#{n}(7) } }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "an iterator inside" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go(k) = k.instance_eval { [7].each { give#{n}(_1) } }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "a proc constant" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.give#{n}(x) = x\n  BODY = proc { give#{n}(7) }\n  def self.go(k) = k.instance_exec(&BODY)\nend\n" }, "Go#{n}.go(Desk#{n})"] },
  "a class body in a block" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go = Class.new(Desk#{n}) { give#{n}(7) }\n  def self.give#{n}(x) = x\nend\n" }, "Go#{n}.go"] },
  "a class body below" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n), "app/models/low#{n}.rb" => "class Low#{n} < Desk#{n}\n  give#{n}(7)\nend\n" }, "Low#{n}"] },
  "inherited hook calls it" => ->(n) { [{ "app/models/desk#{n}.rb" => DESK.(n, "  def self.inherited(k) = (super; k.give#{n}(k))\n  def self.give#{n}(x) = x\n").sub("private", "private; public"), "app/models/low#{n}.rb" => "class Low#{n} < Desk#{n}\nend\n" }, "Low#{n}"] },
  "gem module extended later" => ->(n) { [{ "app/models/desk#{n}.rb" => "class Desk#{n}\n  class << self\n    def run = validates_with(\"a\")\n\n    private\n      def validates_with(text, *) = text.to_s + \"b\"\n  end\nend\n", "app/models/go#{n}.rb" => "class Go#{n}\n  def self.go = Desk#{n}.extend(ActiveModel::Validations::HelperMethods).validates_presence_of(:a)\nend\n" }, "Go#{n}.go", "validates_with"] },
  "gem module included, its hook calls" => ->(n) { [{ "app/models/desk#{n}.rb" => "class Desk#{n}\n  class << self\n    def run = helper_method(\"a\")\n\n    private\n      def helper_method(text) = text.to_s + \"b\"\n  end\n  include ActionController::Cookies\nend\n" }, "Desk#{n}", "helper_method"] },
  "the same, public" => ->(n) { [{ "app/models/desk#{n}.rb" => "class Desk#{n}\n  class << self\n    def run = helper_method(\"a\")\n    def helper_method(text) = text.to_s + \"b\"\n  end\n  include ActionController::Cookies\nend\n" }, "Desk#{n}", "helper_method"] },
  "gem hook run on it" => ->(n) { [{ "app/models/desk#{n}.rb" => "class Desk#{n}\n  class << self\n    def run = include(\"a\")\n  end\nend\n" }, "1", "include"] }
}.freeze
