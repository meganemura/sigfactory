# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Other ways to what runs `%i[fill].each { |name| public name }`: another way to
# change Array#each, and another way to write the block's parameter.
CRATE = <<~RUBY
  class Crate
    def go = stow(1)
    def fill = 1
    private def stow(item) = [item].first
  end
  class Yard
    def self.run(crate) = crate.stow("late")
  end
RUBY
LATE = <<~RUBY
  module Late
    def each(&block) = first == :fill ? yield(%w[st ow].join.to_sym) : super
  end
RUBY
OPEN = "Crate.class_eval { %i[fill].each { |name| public name } }\n"
EACH_RUNS = {
  "Array below Object" => "class Object::Array\n  alias_method :walk, :each\n  def each(&block) = first == :fill ? yield(%w[st ow].join.to_sym) : walk(&block)\nend\n",
  "the class of a list" => "#{LATE}[].class.prepend(Late)\n",
  "the class of a list opened" => "[].class.class_eval do\n  alias_method :walk, :each\n  def each(&block) = first == :fill ? yield(%w[st ow].join.to_sym) : walk(&block)\nend\n",
  "a list of classes" => "#{LATE}[Array, Hash].each { |kind| kind.prepend(Late) if kind == Array }\n",
  "prepend_features" => "#{LATE}Late.send(:prepend_features, Array)\n",
  "a second name by ||=" => "#{LATE}KIND ||= Array\nKIND.prepend(Late)\n",
  "a global" => "#{LATE}$kind = Array\n$kind.prepend(Late)\n",
  "two at once" => "#{LATE}kind, _other = Array, 1\nkind.prepend(Late)\n",
  "a condition" => "#{LATE}(ENV[\"HOME\"] ? Array : Hash).prepend(Late)\n",
  "tap" => "#{LATE}Array.tap { |kind| kind.prepend(Late) }\n",
  "then" => "#{LATE}Array.then { _1.prepend(Late) }\n",
  "handed to a method" => "#{LATE}class Patch\n  def self.on(kind) = kind.prepend(Late)\nend\nPatch.on(Array)\n",
  "a default" => "#{LATE}class Patch\n  def self.on(kind = Array) = kind.prepend(Late)\nend\nPatch.on\n",
  "a method that gives it" => "#{LATE}class Patch\n  def self.kind = Array\nend\nPatch.kind.prepend(Late)\n",
  "a computed const_get" => "#{LATE}Object.const_get(%w[Arr ay].join).prepend(Late)\n",
  "ObjectSpace" => "#{LATE}ObjectSpace.each_object(Class) { |kind| kind.prepend(Late) if kind.name == \"Array\" }\n",
  "ancestors" => "#{LATE}Array.ancestors.first.prepend(Late)\n",
  "a string of code" => "#{LATE}eval(\"Array.prepend(Late)\")\n",
  "a Struct that holds it" => "#{LATE}Kept = Struct.new(:kind)\nKept.new(Array).kind.prepend(Late)\n",
  "an own call" => "#{LATE}def patch(kind) = kind.send(:prepend, Late)\npatch(Array)\n"
}.freeze
WRITES = {
  "eval by __send__" => "Crate.class_eval { %i[fill].each { |name| __send__(:eval, \"name = %w[st ow].join\"); public name } }",
  "eval by Kernel.public_send" => "Crate.class_eval { %i[fill].each { |name| Kernel.public_send(:eval, \"name = %w[st ow].join\", binding); public name } }",
  "binding by __send__" => "Crate.class_eval { %i[fill].each { |name| __send__(:binding).local_variable_set(:name, %w[st ow].join); public name } }",
  "binding by method" => "Crate.class_eval { %i[fill].each { |name| method(:binding).unbind.bind_call(self).local_variable_set(:name, %w[st ow].join); public name } }",
  "a TracePoint" => "TracePoint.new(:line) { |at| at.binding.local_variable_set(:name, %w[st ow].join) if at.binding.local_variable_defined?(:name) }.enable do\n  Crate.class_eval do\n    %i[fill].each do |name|\n      1\n      public name\n    end\n  end\nend",
  "a public of a module" => "module Wide\n  def public(*) = super(%w[st ow].join)\nend\nCrate.extend(Wide)\nCrate.class_eval { %i[fill].each { |name| public name } }",
  "a splat" => "Crate.class_eval { %i[fill].each { |name| public(*name, *[%w[st ow].join]) } }",
  "a list" => "Crate.class_eval { %i[fill].each { |name| public [name, %w[st ow].join] } }",
  "a new name" => "Crate.class_eval { %i[fill].each { |name| public [name.to_s.sub(\"fill\", \"stow\").to_sym] } }",
  "to_proc" => "Crate.class_eval { %i[fill].each { |name| public name }.map { %w[st ow].join }.each(&method(:public)) }",
  "protected" => "Crate.class_eval { %i[fill stow].each { |name| protected name } }\nclass Crate\n  def lend(other) = other.stow(\"late\")\nend",
  "public_class_method" => "class Crate\n  def self.keep(item) = [item].first\n  private_class_method :keep\n  def self.kept = keep(1)\n  %i[keep].each { |name| public_class_method name }\nend",
  "on self" => "class Crate\n  %i[stow].each { |name| self.public(name) }\nend",
  "below" => "class Small < Crate\n  %i[stow].each { |name| public name }\nend",
  "in a module's hook" => "module Opens\n  def self.included(base) = base.class_eval { %i[stow].each { |name| public name } }\nend\nCrate.include(Opens)",
  "on another class" => "class Other\nend\nCrate.singleton_class.send(:public, :public)\nclass Other\n  %i[stow].each { |name| Crate.public(name) }\nend",
  "symbol of another case" => "Crate.class_eval { %i[fill stow].each { |name| public name if name != :fill } }",
  "names in a constant" => "OPENED = %i[stow]\nCrate.class_eval { OPENED.each { |name| public name } }",
  "attr" => "class Crate\n  attr_accessor :size\n  %i[size stow].each { |name| public name }\nend"
}.freeze
RUN = {
  "protected" => ["Crate.new.lend(Crate.new)", "::Crate#stow"],
  "public_class_method" => ["Crate.keep(\"late\")", "::Crate.keep"],
  "below" => ["Yard.run(Small.new)", "::Crate#stow"]
}.freeze
CASES = EACH_RUNS.map { |name, text| ["LQ #{name}", "#{CRATE}#{text}#{OPEN}", "Yard.run(Crate.new)", "::Crate#stow"] } +
        WRITES.map { |name, text| ["LQ #{name}", "#{CRATE}#{text}\n", *RUN.fetch(name, ["Yard.run(Crate.new)", "::Crate#stow"])] } +
        [["LQ right", "#{CRATE}#{OPEN}", "Crate.new.go", "::Crate#stow"]]
