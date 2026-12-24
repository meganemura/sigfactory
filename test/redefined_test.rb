# frozen_string_literal: true

require "test_helper"
require "hegel"
require "sigfactory/outline"
require "sigfactory/redefined"

# Redefined names the defs another definition of the same name on the same
# owner may replace. Ruby itself is the judge: a def it does not name must
# be the method a call reaches once the text is loaded.
class RedefinedTest < Minitest::Test
  include Hegel::Syntax::Methods

  PATH = "lib/box.rb"

  # Each form defines x and makes it return its own symbol, but for the
  # reader, which returns nil, and the def of another name.
  FORMS = [
    ->(i) { "def x = :d#{i}" },
    ->(i) { "define_method(:x) { :m#{i} }" },
    ->(i) { "send(:define_method, \"x\") { :s#{i} }" },
    ->(_) { "attr_reader :x" },
    ->(_) { "alias_method :x, :z" },
    ->(_) { "alias x z" },
    ->(_) { "def y = :y" }
  ].freeze

  def places(text) = Sigfactory::Redefined.places({ PATH => text })

  # Where the texts are the whole app and the booted app says which modules
  # a library holds.
  def whole(&) = Sigfactory::GivenNames.knowing(Sigfactory::GivenNames::Known.new(sent: {}, libraries: Set.new), &)

  def test_an_argument_pack_can_supply_both_an_eval_selector_and_its_body
    ["def self.run(*xs) = public_send(*xs)", "def self.run(...) = public_send(...)",
     "def run(*) = __send__(*)", "def run(*xs) = other.send(*xs)"].each do |dispatch|
      text = "class Box; def x = 1; end\nclass Relay; #{dispatch}; end"
      assert Prism.parse(text).success?, dispatch
      assert places(text).key?([PATH, 1]), dispatch
    end
    refute places("class Box; def x = 1; def self.run(*xs) = public_send(:size, *xs); end").key?([PATH, 1])
  end

  def test_a_def_left_unnamed_is_the_one_ruby_keeps
    Hegel.test(test_cases: 60, seed: 4) do |tc|
      picks = tc.draw(arrays(integers(min_value: 0, max_value: FORMS.size - 1), min_size: 1, max_size: 6))
      name = "RedefinedBox#{tc.draw(integers(min_value: 0, max_value: 1_000_000))}"
      lines = ["class #{name}", "  def z = :z"]
      picks.each { lines << "  #{FORMS.fetch(_1).call(lines.size + 1)}" }
      lines << "end"
      text = "#{lines.join("\n")}\n"
      Object.class_eval(text, PATH, 1)
      returned = Object.const_get(name).new.x if picks.any? { _1 != 6 }
      held = places(text)
      lines.each_with_index do |line, index|
        next unless line.start_with?("  def x")

        number = index + 1
        # A def kept with no reason must be the one a call reaches.
        assert_equal(returned == :"d#{number}", !held.key?([PATH, number]), text)
      end
    ensure
      Object.send(:remove_const, name) if name && Object.const_defined?(name, false)
    end
  end

  def test_the_side_and_the_owner_must_match
    text = <<~RUBY
      class Box
        def x = 1
        def self.y = 1
        class << self
          define_method(:x) { "s" }
        end
      end
      class Crate
        define_method(:y) { "c" }
      end
    RUBY
    assert_empty places(text)
  end

  # Self of a macro's call is a class, and a singleton class is one: what the
  # macro defines on its instances is then a class's own method.
  def test_a_macro_of_an_owner_the_text_does_not_name_is_on_either_side
    box = "class Box\n  def self.body = 1\n  def body = 1\n  class << self\n    extend Notes\n    has_note :body\n  end\nend\n"
    [
      "module Notes\n  def has_note(name) = define_method(name) { 2 }\nend\n",
      "module Notes\n  def has_note(_name) = define_method(:body) { 2 }\nend\n",
      "module Notes\n  def self.has_note(klass) = klass.define_method(:body) { 2 }\nend\n",
      "module Notes\n  def has_note(name) = attr_reader(name)\nend\n",
      "Hook = ->(klass) { klass.class_eval { def body = 2 } }\n"
    ].each { |macro| assert_empty [[PATH, 2], [PATH, 3]] - places(box + macro).keys, macro }
    assert_empty places("#{box}Box.define_method(:size) { 2 }\nclass Crate\n  define_method(:body) { 2 }\nend\n")
  end

  def test_a_splat_of_a_list_that_nothing_can_have_changed_gives_its_names
    at = [PATH, 2]
    lists = ["LIST = %i[size name]\n  attr_accessor *LIST", "LIST = %w[size].freeze\n  LIMIT = 3\n  attr_reader :id, *LIST\n  attr_writer *LIST", "attr_accessor *%i[size]",
             "LIST = %i[size].freeze\n  include Notes\n  attr_accessor *LIST"]
    lists.each do |text|
      assert_empty places("class Box\n  def body = 1\nend\nclass Box\n  #{text}\nend\n"), text
      assert_equal [at], places("class Box\n  def size = 1\nend\nclass Box\n  #{text}\nend\n").keys, text unless text.include?("attr_writer")
    end
    ["LIST = %i[size]\n  LIST << name\n  attr_accessor *LIST", "LIST = %i[size]\n  grow\n  attr_accessor *LIST", "LIST ||= %i[size]\n  attr_accessor *LIST",
     "LIST = [name]\n  attr_accessor *LIST", "LIST = %i[size]\n  attr_accessor *LIST.push(name)", "LIST = %i[size]\n  attr_accessor(*LIST) { 1 }\n  attr_accessor *names",
     "LIST = %i[size]\n  class << self\n    attr_accessor *LIST\n  end\n  attr_accessor *Other::LIST"].each do |text|
      assert_equal [at], places("class Box\n  def body = 1\nend\nclass Box\n  #{text}\nend\n").keys, text
    end
  end

  def test_another_file_counts_whatever_the_order
    first = "class Box\n  def x = 1\nend\n"
    second = "class Box\n  attr_writer :x\n  attr_accessor :x\nend\n"
    found = Sigfactory::Redefined.places({ "a.rb" => first, "b.rb" => second })
    assert_equal({ ["a.rb", 2] => "attr_accessor at b.rb:3 may replace it" }, found)
  end

  def test_a_constant_receiver_and_a_class_eval_block_name_the_owner
    text = <<~RUBY
      module Shop
        class Box
          def x = 1
          def w = 1
        end
        Box.define_method(:x) { "o" }
        ::Shop::Box.class_eval do
          attr_reader :w
        end
      end
    RUBY
    assert_equal [["lib/box.rb", 3], ["lib/box.rb", 4]], places(text).keys.sort
  end

  def test_a_computed_name_or_a_later_body_replaces_any
    computed = "class Box\n  def x = 1\n  NAMES.each { define_method(_1) { 2 } }\nend\n"
    assert_equal ["define_method at lib/box.rb:3 may replace it"], places(computed).values
    sent = "class Box\n  def x = 1\n  send(name, :x)\nend\n"
    assert_equal ["send of a computed name at lib/box.rb:3 may replace it"], places(sent).values
    # A definer in a def runs when the def is called, after the class body.
    later = "class Box\n  def setup\n    self.class.send(:remove_method, :x)\n  end\n  def x = 1\nend\n"
    assert_equal [["lib/box.rb", 5]], places(later).keys
  end

  def test_a_frozen_literal_table_bounds_the_names
    text = <<~TEXT
      class Box
        OPS = [%i[plus + add], %i[minus -]].freeze
        OPS.each { |(name, op, other)| define_method(name) { op } }
        %w[open shut].each { |state| define_method("\#{state}?") { true } }
        def plus = 1
        def help = 1
        def open? = true
        def opened? = true
        def x = 1
      end
    TEXT
    found = places(text)
    assert_equal [["lib/box.rb", 5], ["lib/box.rb", 7]], found.keys.sort
  end

  def test_a_table_that_may_change_bounds_nothing
    thawed = "class Box\n  OPS = [:plus]\n  OPS.each { |name| define_method(name) { 1 } }\n  def help = 1\nend\n"
    assert_equal [["lib/box.rb", 4]], places(thawed).keys
    rewritten = "class Box\n  [:plus].each { |name| name = :help; define_method(name) { 1 } }\n  def help = 1\nend\n"
    assert_equal [["lib/box.rb", 3]], places(rewritten).keys
  end
  # Each case leaves the def at line 2 to a later definition Ruby keeps.
  REPLACED = {
    "prepend named in a list" => "class Box\n  def x = 1\nend\n%i[prepend].each { Box.send(_1, M) }\n",
    "prepend on a receiver the text does not name" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:x) { 2 }\nend\npick.prepend(M)\n",
    "prepend on such a receiver of a module with a macro" => "class Box\n  def x = 1\nend\nmodule M\n  gives :x\nend\npick.prepend(M)\n",
    "prepend on such a receiver of a module that hands itself on" => "class Box\n  def x = 1\nend\nmodule M\n  Kit.install(self)\nend\npick.prepend(M)\n",
    "prepend on such a receiver of a module a library's hook reaches" => "class Box\n  def x = 1\nend\nmodule M\n  extend Kit\nend\npick.prepend(M)\n",
    "prepend on such a receiver where another module goes into any" => "class Box\n  def x = 1\nend\nmodule M\nend\nmodule N\n  define_method(:x) { 2 }\nend\npick.prepend(M)\nother.include(N)\n",
    "prepend on such a receiver where a library's module goes into any" => "class Box\n  def x = 1\nend\nmodule M\nend\npick.prepend(M)\nother.include(Kit)\n",
    "prepend on such a receiver where a value goes into any" => "class Box\n  def x = 1\nend\nmodule M\nend\npick.prepend(M)\nother.include(kit)\n",
    "prepend on such a receiver beside another value" => "class Box\n  def x = 1\nend\nmodule M\nend\npick.prepend(M, kit)\n",
    "prepend on such a receiver in a class whose superclass may hold the name" => "class Box\n  def x = 1\nend\nmodule M\nend\nclass Out < Kit\n  kind.prepend(M)\nend\n",
    "prepend on such a receiver in a module that a library's may give the name" => "class Box\n  def x = 1\nend\nmodule M\nend\nmodule Out\n  include Kit\n  kind.prepend(M)\nend\n",
    "prepend on such a receiver in a singleton class" => "class Box\n  def x = 1\nend\nmodule M\nend\nclass << Out\n  kind.prepend(M)\nend\n",
    "prepend on such a receiver in a string" => "class Box\n  def x = 1\nend\nmodule M\nend\npick.class_eval(\"prepend M\")\n",
    "prepend on such a receiver of a constant set by a call" => "class Box\n  def x = 1\nend\nmodule M\nend\nObject.const_set(:M, Kit)\npick.prepend(M)\n",
    "prepend on such a receiver of a constant a call may set" => "class Box\n  def x = 1\nend\nmodule M\nend\nObject.const_set(name, Kit)\npick.prepend(M)\n",
    "prepend on such a receiver of a constant removed by a send" => "class Box\n  def x = 1\nend\nmodule M\nend\nObject.send(:remove_const, :M)\npick.prepend(M)\n",
    "prepend on such a receiver where Module answers prepend" => "class Box\n  def x = 1\nend\nmodule M\nend\nclass Module\n  define_method(:prepend) { |other| super(Kit) }\nend\npick.prepend(M)\n",
    "prepend on such a receiver of a module that answers prepend" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:prepend) { |other| super(Kit) }\nend\npick.prepend(M)\nCrate.prepend(M)\n",
    "prepend of a module that a superclass may hold too" => "class Box < Base\n  def x = 1\n  prepend M\nend\nclass Base\n  module M\n    define_method(:x) { 2 }\n  end\nend\nmodule M\nend\n",
    "prepend on the constant of a module with a macro" => "class Box\n  def x = 1\nend\nmodule M\n  gives :x\nend\nBox.prepend(M)\n",
    "prepend through an alias" => "class Box\n  def x = 1\nend\nclass Module\n  alias pp prepend\nend\nBox.pp(M)\n",
    "prepend through alias_method" => "class Box\n  def x = 1\nend\nclass Module\n  alias_method :pp, :prepend\nend\nBox.pp(M)\n",
    "prepend_features on the module" => "class Box\n  def x = 1\nend\nmodule M\n  def x = 2\nend\nM.prepend_features(Box)\n",
    "prepend_features in the module" => "class Box\n  def x = 1\nend\nmodule M\n  def x = 2\n  prepend_features(Box)\nend\n",
    "prepend bound to a class" => "class Box\n  def x = 1\nend\nModule.instance_method(:prepend).bind_call(Box, M)\n",
    "prepend as a method object" => "class Box\n  def x = 1\nend\nBox.method(:prepend).call(M)\n",
    "prepend of a module the texts define" => "class Box\n  def x = 1\n  prepend M\nend\nmodule M\n  def x = 2\nend\n",
    "prepend on the constant" => "class Box\n  def x = 1\nend\nmodule M\n  def x = 2\nend\nBox.prepend(M)\n",
    "prepend of a module the texts do not define" => "class Box\n  def x = 1\n  prepend Other\nend\n",
    "prepend of a module that includes another" => "class Box\n  def x = 1\n  prepend M\nend\nmodule M\n  include N\nend\n",
    "prepend of a module something else mixes into" => "class Box\n  def x = 1\n  prepend M\nend\nmodule M\nend\nM.include(N)\n",
    "prepend in a singleton class" => "class Box\n  def self.x = 1\n  class << self\n    prepend M\n  end\nend\nmodule M\n  def x = 2\nend\n",
    "prepend on a singleton class" => "class Box\n  def self.x = 1\nend\nmodule M\n  def x = 2\nend\nBox.singleton_class.prepend(M)\n",
    "prepend on the singleton class of self" => "class Box\n  def self.x = 1\n  singleton_class.prepend M\nend\nmodule M\n  def x = 2\nend\n",
    "prepend on a singleton class of a module the texts do not define" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.prepend(Kit)\n",
    "prepend on a singleton class of a module that includes another" => "class Box\n  def self.x = 1\nend\nmodule M\n  include Kit\nend\nBox.singleton_class.prepend(M)\n",
    "prepend on a singleton class of a module with a macro" => "class Box\n  def self.x = 1\nend\nmodule M\n  gives :x\nend\nBox.singleton_class.prepend(M)\n",
    "prepend on a singleton class of a constant a value sets" => "class Box\n  def self.x = 1\nend\nmodule M\nend\nM = Kit\nBox.singleton_class.prepend(M)\n",
    "prepend on the singleton class of a constant a value sets" => "class Box\n  def self.x = 1\nend\nmodule M\nend\nTop = Box\nTop.singleton_class.prepend(M)\n",
    "prepend of a new module" => "class Box\n  def x = 1\nend\nBox.prepend(Module.new { define_method(:x) { 2 } })\n",
    "prepend on a receiver the text does not settle" => "class Box\n  def self.x = 1\nend\nobj.prepend(M)\n",
    "prepend on self in a block" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:x) { 2 }\nend\nhook { prepend M }\n",
    "prepend in a hook" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:x) { 2 }\n  included { |base| base.prepend(M) }\nend\n",
    "define_method on a constant a text assigns" => "class Box\n  def x = 1\nend\nTarget = flag ? Box : Crate\nTarget.define_method(:x) { 2 }\n",
    "class_eval block on a constant a text assigns" => "class Box\n  def x = 1\nend\nTarget = pick\nTarget.class_eval { define_method(:x) { 2 } }\n",
    "singleton_class.define_method" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.define_method(:x) { 2 }\n",
    "singleton_class.send" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.send(:define_method, :x) { 2 }\n",
    "def on the constant" => "class Box\n  def self.x = 1\nend\ndef Box.x = 2\n",
    "class << the constant" => "class Box\n  def self.x = 1\nend\nclass << Box\n  attr_reader :x\nend\n",
    "instance_eval block" => "class Box\n  def x = 1\nend\nBox.instance_eval { define_method(:x) { 2 } }\n",
    "class_eval string" => "class Box\n  def x = 1\nend\nBox.class_eval(\"def x = 2\")\n",
    "public_send of a module_eval string" => "class Box\n  def x = 1\nend\nBox.public_send(:module_eval, \"def x = 2\")\n",
    "__send__ of instance_eval" => "class Box\n  def x = 1\nend\nBox.__send__(\"instance_eval\") { define_method(:x) { 2 } }\n",
    "class_eval computed string" => "class Box\n  def x = 1\n  class_eval(code)\nend\n",
    "class_eval computed string on another class" => "class Box\n  def x = 1\nend\nclass Crate\nend\nCrate.class_eval(code)\n",
    "eval computed string in another class" => "class Box\n  def x = 1\nend\nclass Crate\n  eval(code)\nend\n",
    "instance_eval computed string at the top" => "class Box\n  def x = 1\nend\nobj.instance_eval(code)\n",
    "send of a literal eval with a computed string" => "class Box\n  def x = 1\nend\nCrate.send(:class_eval, code)\n",
    "computed send with a computed string" => "class Box\n  def x = 1\nend\nCrate.send(name, code)\n",
    "method object of an eval" => "class Box\n  def x = 1\nend\nCrate.method(:class_eval).call(code)\n",
    "alias of an eval" => "class Box\n  def x = 1\nend\nclass Crate\n  class << self\n    alias_method :ce, :class_eval\n  end\nend\nCrate.ce(code)\n",
    "eval in the body" => "class Box\n  def x = 1\n  eval(\"def x = 2\")\nend\n",
    "method object" => "class Box\n  def x = 1\n  method(:define_method).call(:x) { 2 }\nend\n",
    "concern included" => "module Part\n  def x = 1\nend\nmodule Hook\n  included do\n    define_method(:x) { 2 }\n  end\nend\n",
    "delegate" => "class Box\n  def x = 1\n  delegate :x, to: :other\nend\n",
    "delegate with a prefix" => "class Box\n  def other_x = 1\n  delegate :x, to: :other, prefix: true\nend\n",
    "delegate with a computed prefix" => "class Box\n  def any_x = 1\n  delegate :x, to: :other, prefix: name\nend\n",
    "class_attribute" => "class Box\n  def x? = 1\n  class_attribute :x\nend\n",
    "class_attribute on the class" => "class Box\n  def self.x = 1\n  class_attribute :x\nend\n",
    "config_accessor" => "class Box\n  def x = 1\n  config_accessor :x\nend\n",
    "config_accessor on the class" => "class Box\n  def self.x = 1\n  config_accessor :x\nend\n",
    "cattr_accessor" => "class Box\n  def x = 1\n  cattr_accessor :x\nend\n",
    "mattr_writer" => "module Box\n  def self.x=(value)\n    1\n  end\n  mattr_writer :x\nend\n",
    "alias_attribute" => "class Box\n  def x_changed? = 1\n  alias_attribute :x, :y\nend\n",
    "attribute" => "class Box\n  def x = 1\n  attribute :x, :integer\nend\n",
    "module_function before a def" => "module Box\n  def self.x = 1\n  module_function\n  def x = 2\nend\n",
    "send of module_function" => "module Box\n  def self.x = 1\n  send(:module_function)\n  def x = 2\nend\n",
    "computed send before a def" => "module Box\n  def self.x = 1\n  send(name)\n  def x = 2\nend\n",
    "method object of module_function" => "module Box\n  def self.x = 1\n  method(:module_function).call(:x)\nend\n",
    "alias of module_function" => "module Box\n  def self.x = 1\n  def x = 2\n  alias mf module_function\n  mf :x\nend\n",
    "public_instance_method of define_method" => "class Box\n  def x = 1\nend\nModule.public_instance_method(:define_method).bind_call(Box, :x) { 2 }\n",
    "send of instance_method" => "class Box\n  def x = 1\nend\nModule.send(:instance_method, :define_method).bind_call(Box, :x) { 2 }\n",
    "send of public_instance_method" => "class Box\n  def x = 1\nend\nModule.send(:public_instance_method, :define_method).bind_call(Box, :x) { 2 }\n",
    "bind_call of module_function" => "module Box\n  def self.x = 1\n  Module.instance_method(:module_function).bind_call(self)\nend\n",
    "define_method of a method object of module_function" => "module Box\n  def self.x = 1\n  Module.define_method(:mf, Module.instance_method(:module_function))\n  mf :x\nend\n",
    "module_function of a name" => "module Box\n  def self.x = 1\n  def x = 2\n  module_function :x\nend\n",
    "delegate_missing_to" => "class Box\n  def method_missing(*) = 1\n  delegate_missing_to :other\nend\n"
  }.freeze

  # No constant names such a class, but the module's method runs on its
  # objects, where the class's own def answers first.
  def test_a_def_of_a_class_made_from_nothing_counts_for_the_modules_that_its_block_mixes_in
    ["Class.new do\n  include Box\n  def x = 2\nend", "Class.new do\n  extend Box\n  def self.x = 2\nend", "Struct.new(:y) do\n  include mod\n  def x = 2\nend",
     "Class.new do\n  [Box].each { include(_1) }\n  def x = 2\nend"].each do |made|
      assert_includes places("module Box\n  def x = 1\nend\ndef make(mod)\n  kind = #{made}\n  kind.new.x\n  7\nend\n").keys, [PATH, 2], made
    end
  end

  def test_each_later_definition_of_the_name_withdraws_the_def
    REPLACED.each do |label, text|
      assert_equal [[PATH, 2]], places(text).keys, label
      assert_equal [[PATH, 2]], whole { places(text) }.keys, label
    end
  end

  # The block of a concern runs on any class, but the constant in it is read
  # where the block is written, so the names in front are in sight.
  def test_a_module_that_a_block_prepends_counts_by_its_names
    box = "class Box\n  def x = 1\nend\n"
    front = "module Out\n  extend ActiveSupport::Concern\n  included { prepend Front }\n  module Front\n    def %s = 2\n  end\nend\n"
    {
      "a module of the concern" => front, "a module beside the concern" => "module Front\n  def %s = 2\nend\nmodule Out\n  included { prepend Front }\nend\n",
      "a send of the mixer" => "module Front\n  def %s = 2\nend\nmodule Out\n  included { send(:prepend, Front) }\nend\n",
      "beside a spec that mixes a library's modules into its group" => "#{front}RSpec.configure { |config| config.include Kit }\nRSpec.describe Box do\n  include Lid\n  context(\"in\") { include Lid }\n  it { expect(kinds).to include(Lid, Kit) }\nend\n",
      "beside a module written in place" => "#{front}pick.prepend(Module.new { def y = 2 })\n", "beside a choice of two sends" => "#{front}text.send(first? ? :sub : :gsub, from, to)\n"
    }.each do |label, text|
      assert_includes whole { places(box + format(text, "x")) }.keys, [PATH, 2], label
      refute_includes whole { places(box + format(text, "y")) }.keys, [PATH, 2], label
    end
    ["pick.prepend(Module.new { def x = 2 })\n", "pick.include(Kit)\n", "RSpec.configure { |config| config = Front; config.include Kit }\n", "describe { pick.include(Kit) }\n",
     "text.send(first? ? :include : :gsub, Kit)\n", "pick.send(:include, Kit)\n"].each do |beside|
      assert_includes whole { places(box + format(front, "y") + beside) }.keys, [PATH, 2], beside
    end
  end

  # The same macros leave other names, the other side, and defs after
  # them alone.
  KEPT = {
    "def in a class made from nothing" => "module Box\n  def x = 1\nend\nkind = Class.new { def x = 2 }\nkind.new.x\n",
    "def in a made class beside an include of another module" => "module Box\n  def x = 1\nend\nmodule Crate\nend\nkind = Class.new do\n  include Crate\n  def x = 2\nend\nkind.new.x\n",
    "prepend on a receiver the text does not name" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:y) { 2 }\nend\npick.prepend(M)\n",
    "prepend on self in the block of a hook" => "class Box\n  def x = 1\nend\nmodule M\n  private\n    define_method(:y) { 2 }\nend\non_load(:box) { prepend M }\n",
    "prepend of a concern in the block of a hook" => "class Box\n  def x = 1\nend\nmodule M\n  extend ActiveSupport::Concern\n  included { before_action :y }\n  define_method(:y) { 2 }\nend\non_load(:box) { |kind| kind.prepend ::M }\n",
    "include in a new class" => "class Box\n  def x = 1\nend\nmodule M\n  define_method(:y) { 2 }\nend\npick.prepend(M)\nClass.new.include(Kit).new\n",
    "prepend on a singleton class of a module without the name" => "class Box\n  def self.x = 1\nend\nmodule M\n  def y = 2\nend\nBox.singleton_class.prepend(M)\n",
    "prepend of a module without the name" => "class Box\n  def x = 1\n  prepend M\nend\nmodule M\n  def y = 2\nend\n",
    "extend on a self the text does not settle" => "class Box\n  def x = 1\n  prepend M\nend\nmodule M\n  def y = 2\nend\nhook { extend Other }\n",
    "prepend in a class body in a block" => "hook do\n  class Box\n    def x = 1\n    prepend M\n  end\nend\nmodule M\n  def y = 2\nend\n",
    "define_method of a method object of another method" => "module Box\n  def self.x = 1\n  def x = 2\n  define_method(:esc, Kernel.instance_method(:format))\n  esc :x\nend\n",
    "module_function in another body" => "module Box\n  def self.x = 1\n  module_function\n  class Inner\n    def x = 2\n  end\nend\n",
    "delegate of another name" => "class Box\n  def x = 1\n  delegate :y, to: :other\nend\n",
    "delegate with another prefix" => "class Box\n  def x = 1\n  delegate :x, to: :other, prefix: :mine\nend\n",
    "attr on the singleton class of another" => "class Box\n  def self.x = 1\nend\nCrate.singleton_class.define_method(:x) { 2 }\n",
    "a def after the macro" => "class Box\n  cattr_accessor :x\n  def x = 1\nend\n",
    "class_eval string of another name" => "class Box\n  def x = 1\nend\nBox.class_eval(\"def y = 2\")\n",
    # In an instance method self is an object, so a definer it calls on
    # self is the object's own method.
    "definer in an instance method" => "class Box\n  def x = 1\n  def build = define_method(:x)\n  def define_method(name) = name\nend\n",
    "computed send in an instance method" => "class Box\n  def x = 1\n  def relay(name) = send(name)\nend\n",
    # A computed send defines at most the names it passes.
    "computed send with no argument" => "class Box\n  def x = 1\n  def relay(name) = other.__send__(name)\nend\n",
    "computed send of other names" => "class Box\n  def x = 1\n  def relay(name) = other.public_send(name, :y, 1, nil)\nend\n",
    # A local that only holds literal names sends one of them.
    "send of a literal local" => "class Box\n  def x = 1\n  def pick(key, exact)\n    finder = exact ? :[] : :assoc\n    @row.public_send(finder, key)\n  end\nend\n",
    "require of a literal path" => "class Box\n  def x = 1\nend\nrequire \"json\"\n",
    "result with no template" => "class Box\n  def x = 1\nend\nreport.result\n",
    "load of a gem executable" => "class Box\n  def x = 1\nend\nload Gem.bin_path(\"rake\", \"rake\")\n",
    "load of data" => "class Box\n  def x = 1\nend\nMarshal.load(data)\n",
    "run beside a heredoc that opens with the word of a template class" => "class Box\n  def x = 1\nend\nerb_template <<~ERB\n  <b></b>\nERB\nRake.application.run\n",
    "run beside a text for people that names a template class" => "class Box\n  def x = 1\nend\nstep \"Style: ERB\", \"bundle exec erb_lint --lint-all\"\nRake.application.run\n",
    "run beside a text with a value that names a template class" => "class Box\n  def x = 1\nend\nputs \"ERB files: \#{Dir['*.erb'].size}\"\nRake.application.run\n",
    "run of an example beside a template escape" => "class Box\n  def x = 1\nend\nERB::Util.html_escape(text)\naround { |example| example.run }\n"
  }.freeze

  # A receiver the text does not name may hold any class: a hook's
  # argument, a local, an instance variable, a parameter, what a call
  # returns.
  ANY_OWNER = {
    "hook argument" => "class Box\n  def x = 1\nend\nmodule Hook\n  def self.included(base) = base.define_method(:x) { 2 }\nend\n",
    "local" => "class Box\n  def x = 1\nend\nk = Box\nk.define_method(:x) { 2 }\n",
    "parameter sent a definer" => "class Box\n  def x = 1\nend\ndef patch(k) = k.send(:define_method, :x) { 2 }\n",
    "computed send on an object" => "class Box\n  def x = 1\n  def relay(name, *rest) = other.__send__(name, *rest)\nend\n",
    "computed send of a computed argument" => "class Box\n  def x = 1\n  def relay(name, value) = other.public_send(name, value)\nend\n",
    "computed send of a string" => "class Box\n  def x = 1\nend\ndef pt(m) = Box.send(m, \"def x = 2\")\n",
    "computed send of an interpolated string" => "class Box\n  def x = 1\nend\ndef pt(m, k) = Box.send(m, \"y_\#{k}\")\n",
    "computed send with a block" => "class Box\n  def x = 1\nend\ndef pt(m) = Box.send(m) { define_method(:x) { 2 } }\n",
    "computed send with a block argument" => "class Box\n  def x = 1\nend\ndef pt(m, b) = Box.send(m, &b)\n",
    "literal local holding a string" => "class Box\n  def x = 1\nend\ndef pt(m)\n  code = \"def x = 2\"\n  Box.send(m, code)\nend\n",
    "definer on an instance variable" => "class Box\n  def x = 1\n  def build = @builder.undef_method(:x)\nend\n",
    "block on a parameter" => "class Box\n  def x = 1\nend\ndef hook(klass) = klass.instance_eval { alias_method :x, :to_s }\n",
    "class_eval block on a parameter" => "class Box\n  def x = 1\nend\ndef hook(klass) = klass.class_eval { define_method(:x) { 2 } }\n",
    "superclass" => "class Box\n  def x = 1\nend\nclass Crate < Box\nend\nCrate.superclass.define_method(:x) { 2 }\n",
    "const_get" => "class Box\n  def x = 1\nend\nObject.const_get(:Box).alias_method(:x, :to_s)\n",
    "def on a local" => "class Box\n  def self.x = 1\n  def self.wrap(type)\n    def type.x = 2\n  end\nend\n",
    "send of class_eval with a def in a block" => "class Box\n  def x = 1\nend\nBox.send(:class_eval) { def x = 2 }\n",
    "send of a local written twice" => "class Box\n  def x = 1\n  def pick(key)\n    finder = :assoc\n    finder = key\n    @row.public_send(finder, key)\n  end\nend\n",
    "send of a local a block parameter shadows" => "class Box\n  def x = 1\n  def pick(keys)\n    finder = :assoc\n    keys.each { |finder| @row.public_send(finder, keys) }\n  end\nend\n",
    "literal local naming class_eval with a block" => "class Box\n  def x = 1\nend\ndef pt\n  m = :class_eval\n  Box.send(m) { def x = 2 }\nend\n",
    "literal local naming class_eval with a string" => "class Box\n  def x = 1\nend\ndef pt\n  m = :class_eval\n  Box.send(m, \"def x = 2\")\nend\n",
    "send of a send" => "class Box\n  def x = 1\nend\nBox.send(:send, :define_method, :x) { 2 }\n",
    "send of a method object by a local" => "class Box\n  def x = 1\nend\ndef pt\n  m = :method\n  Box.send(m, :define_method).call(:x) { 2 }\nend\n",
    "send of a method object" => "class Box\n  def x = 1\nend\nBox.send(:method, :define_method).call(:x) { 2 }\n",
    "send of a literal local beside a block" => "class Box\n  def x = 1\n  def pick(key)\n    finder = :assoc\n    run { 1 }\n    @row.public_send(finder, key)\n  end\nend\n",
    "method object held in a local" => "class Box\n  def x = 1\nend\nm = Box.method(:define_method)\nm.call(:x) { 2 }\n",
    "instance method bound later" => "class Box\n  def x = 1\nend\nModule.instance_method(:define_method).bind(Box).call(:x) { 2 }\n",
    "computed send passed a definer name" => "class Box\n  def x = 1\nend\ndef pt(m) = Box.send(m, :define_method).call(:x) { 2 }\n",
    "eval at the top" => "class Box\n  def x = 1\nend\neval(\"class Box; def x = 2; end\")\n",
    "singleton def on an object" => "class Box\n  def x = 1\n  def self.make\n    obj = new\n    def obj.x = 2\n    obj\n  end\nend\n",
    "class << an object" => "class Box\n  def x = 1\n  def self.make\n    obj = new\n    class << obj\n      def x = 2\n    end\n    obj\n  end\nend\n",
    "class << self in an instance method" => "class Box\n  def x = 1\n  def tweak\n    class << self\n      def x = 2\n    end\n  end\nend\n",
    "define_singleton_method on self" => "class Box\n  def x = 1\n  def tweak = define_singleton_method(:x) { 2 }\nend\n",
    "extend of self" => "class Box\n  def x = 1\n  def tweak = extend(Other)\nend\n",
    "extend on an object" => "class Box\n  def x = 1\nend\ndef tweak(obj) = obj.extend(Other)\n",
    "instance_eval of a string on an object" => "class Box\n  def x = 1\nend\ndef tweak(obj) = obj.instance_eval(\"def x = 2\")\n",
    "singleton_class.define_method in an instance method" => "class Box\n  def x = 1\n  def tweak = singleton_class.define_method(:x) { 2 }\nend\n",
    "singleton_class class_eval of a string" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.class_eval(\"def x = 2\")\n",
    "singleton_class class_eval alias_method" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.class_eval { alias_method :x, :to_s }\n",
    "singleton_class class_eval undef_method" => "class Box\n  def self.x = 1\nend\nBox.singleton_class.class_eval { undef_method :x }\n",
    "prepend of a new module in a local" => "class Box\n  def x = 1\nend\nhook do\n  fns = Module.new do\n    def x = 2\n  end\n  on_load { prepend fns }\nend\n",
    "prepend of a new module a call can reach" => "class Box\n  def x = 1\nend\nhook do\n  fns = Module.new do\n    def y = 2\n  end\n  fns.define_method(:x) { 3 }\n  on_load { prepend fns }\nend\n",
    "prepend of a new module written twice" => "class Box\n  def x = 1\nend\nfns = Module.new { def y = 2 }\nfns = Module.new { def x = 2 }\non_load { prepend fns }\n",
    "prepend of a new module with a definer" => "class Box\n  def x = 1\nend\nfns = Module.new do\n  def y = 2\n  alias_method :x, :y\nend\non_load { prepend fns }\n",
    "prepend of a new module whose def defines" => "class Box\n  def x = 1\nend\nfns = Module.new do\n  def y\n    def x = 2\n  end\nend\non_load { prepend fns }\n",
    "eval of an instruction sequence" => "class Box\n  def x = 1\nend\nRubyVM::InstructionSequence.compile(code).eval\n",
    "result of a template" => "class Box\n  def x = 1\nend\nERB.new(code).result\n",
    "result of a template from a heredoc" => "class Box\n  def x = 1\nend\nt = ERB.new(<<~ERB)\n  <b></b>\nERB\nkeep(t)\nview.result\n",
    "result where a heredoc names a template class" => "class Box\n  def x = 1\nend\nObject.const_get(<<~ERB.strip).new(code)\n  ERB\nERB\nview.result\n",
    "to_proc of a definer" => "class Box\n  def x = 1\nend\n:define_method.to_proc.call(Box, :x) { 2 }\n",
    "block argument of a template runner" => "class Box\n  def x = 1\nend\n[ERB.new(code)].each(&:result)\n",
    "method object of a definer bound elsewhere" => "class Box\n  def x = 1\nend\nOther.method(:define_method).unbind.bind_call(Box, :x) { 2 }\n",
    "refinement of the class" => "class Box\n  def x = 1\nend\nmodule Tweak\n  refine(Box) { def x = 2 }\nend\n",
    "load of a gem executable where Gem gets another bin_path" => "class Box\n  def x = 1\nend\ndef Gem.bin_path(*) = path\nload Gem.bin_path(\"rake\", \"rake\")\n",
    "load of a gem executable where the constant Gem is set" => "class Box\n  def x = 1\nend\nObject.const_set(:Gem, Finder)\nload Gem.bin_path(\"rake\", \"rake\")\n",
    "load of a computed path" => "class Box\n  def x = 1\nend\nload File.join(dir, name)\n",
    "load of a gem executable a local names" => "class Box\n  def x = 1\nend\nload Gem.bin_path(name, \"rake\")\n",
    "load of a gem executable path changed" => "class Box\n  def x = 1\nend\nload Gem.bin_path(\"rake\", \"rake\").sub(\"rake\", other)\n",
    "load of bin_path of another receiver" => "class Box\n  def x = 1\nend\nload Finder.bin_path(\"rake\", \"rake\")\n",
    "send of load of a computed path" => "class Box\n  def x = 1\nend\nKernel.send(:load, path)\n",
    "def_method of a template" => "class Box\n  def x = 1\nend\nERB.new(code).def_method(Box, :x)\n",
    "send of eval of an instruction sequence" => "class Box\n  def x = 1\nend\nRubyVM::InstructionSequence.compile(code).send(:eval)\n",
    "alias of load" => "class Box\n  def x = 1\nend\nmodule Kernel\n  alias_method :ld, :load\nend\nld(path)\n",
    "alias of a template result" => "class Box\n  def x = 1\nend\nclass ERB\n  alias_method :go, :result\nend\nERB.new(code).go\n",
    "method object of load" => "class Box\n  def x = 1\nend\nmethod(:load).call(path)\n",
    "load in a string a class_eval runs" => "class Box\n  def x = 1\nend\nCrate.class_eval(\"load(path)\")\n",
    "result of a template in a local" => "class Box\n  def x = 1\nend\ndef go(code)\n  t = ERB.new(code)\n  t.result(binding)\nend\n",
    "result of a template held in an instance variable" => "class Box\n  def x = 1\nend\n@t = ERB.new(code)\ndef go = @t.result\n",
    "result of a template a local hands on" => "class Box\n  def x = 1\nend\nt = ERB.new(code)\nkeep(t)\ndef go(other) = other.result\n",
    "result of a template copied" => "class Box\n  def x = 1\nend\nt = ERB.new(code).dup\nt.result\n",
    "result of a template a lambda's write gives" => "class Box\n  def x = 1\nend\n-> { t = ERB.new(code) }.call.result\n",
    "result of a template a chained write hands on" => "class Box\n  def x = 1\nend\nother = (t = ERB.new(code))\nother.result\n",
    "result of a template a def's last write returns" => "class Box\n  def x = 1\nend\ndef make(code)\n  t = ERB.new(code)\nend\nmake(code).result\n",
    "load of a gem executable where a nested Gem answers" => "class Box\n  def x = 1\n  module Gem\n    def self.bin_path(*) = path\n  end\n  load Gem.bin_path(\"rake\", \"rake\")\nend\n",
    "load of a gem executable where a nested Gem is opened" => "class Box\n  def x = 1\n  class Gem < Finder\n  end\n  load Gem.bin_path(\"rake\", \"rake\")\nend\n",
    "result where a template class is a value" => "class Box\n  def x = 1\nend\nk = Erubi::Engine\nrender_with(k).run\n",
    "result where a string names a template class" => "class Box\n  def x = 1\nend\nObject.const_get(\"ERB\").new(code)\nview.result\n",
    "result where a string of code makes a template" => "class Box\n  def x = 1\nend\nt = eval(\"ERB.new code\")\nview.result\n",
    "result where a sent string of code makes a template" => "class Box\n  def x = 1\nend\nt = view.send(:instance_eval, \"ERB.new code\")\nview.result\n",
    "result where a value in a text makes a template" => "class Box\n  def x = 1\nend\nputs \"ERB files: \#{@t = ERB.new(code)}\"\nview.result\n",
    "result where a class's name is cut out of a list" => "class Box\n  def x = 1\nend\n\"ERB,Haml\".split(\",\").map { Object.const_get(_1).new(code) }\nview.result\n",
    "result where a class's name is cut out of a setting" => "class Box\n  def x = 1\nend\nObject.const_get(YAML.load(\"engine: ERB\")[\"engine\"]).new(code)\nview.result\n",
    "result where a method of the app takes a text with a class's name" => "class Box\n  def x = 1\nend\ndef step(text) = Object.const_get(text.split.last).new(code)\nstep(\"Style: ERB\")\nview.result\n"
  }.freeze

  def test_a_receiver_the_text_does_not_name_may_hold_any_class
    ANY_OWNER.each do |label, text|
      assert_includes places(text).keys, [PATH, 2], label
    end
  end

  # A loop over a literal hash defines methods by its keys, where no text may
  # give the hash another key first.
  def test_a_loop_over_a_literal_hash_gives_the_names_of_its_keys
    names = lambda do |hash, loop, more = ""|
      text = "class Box\n  DAYS = #{hash}\n  #{more}\n  #{loop}\nend\n"
      Sigfactory::Redefined.definitions({ PATH => text }).select { _1.label == "define_method" }.map(&:names)
    end
    days = %w[last_day last_week]
    hash = "{ \"last_day\" => { size: 1 }, \"last_week\" => { size: 7 } }"
    ["DAYS.each { |key, day| define_method(key) { day } }", "DAYS.each_pair do |key, day|\n    define_method(key) { day }\n  end", "DAYS.each_key { |key| define_method(key) { key } }", "DAYS.keys.each { |key| define_method(key) { key } }",
     "DAYS.each_with_index { |(key, day), at| define_method(key) { at } }", "DAYS.each { |(key, _)| define_method(key) { key } }", "#{hash}.each { |key, _| define_method(key) { key } }"].each do |loop|
      assert_equal days, Class.new { class_eval(loop.gsub("DAYS", hash), __FILE__, __LINE__) }.public_instance_methods(false).map(&:to_s).sort, loop
      assert_equal [days], names.(hash, loop), loop
      assert_equal [days], names.("#{hash}.freeze", loop, "Kit.show(DAYS)"), loop
    end
    by_key = "DAYS.each { |key, day| define_method(key) { day } }"
    ["def self.at(key) = DAYS[key]", "validates :day, inclusion: { in: DAYS.keys }", "def self.go\n    DAYS.each { |_| one }\n    nil\n  end"].each { |more| assert_equal [days], names.(hash, by_key, more), more }
    ["DAYS[\"last_year\"] = 1", "DAYS.store(\"last_year\", 1)", "Kit.grow(DAYS)", "days = DAYS", "Box::DAYS.delete(\"last_day\")", "DAYS.each { |_| one }.store(\"last_year\", 1)", "def self.days = DAYS.each { |_| one }", "const_get(:DAYS).store(\"a\", 1)",
     "\"Box::DAYS\".constantize.store(\"a\", 1)", "DAYS = {}", "DAYS.tap { |days| days[\"a\"] = 1 }", "DAYS.to_h.store(\"a\", 1)", "DAYS[\"a\"] ||= 1", "DAYS[\"a\"], b = 1, 2"].each { |more| assert_equal [nil], names.(hash, by_key, more), more }
    ["DAYS.each { |pair| define_method(pair) { 1 } }", "DAYS.each_with_index { |pair, at| define_method(pair) { at } }", "DAYS.map { |key, _| define_method(key) { 1 } }", "DAYS.each { |key, day| define_method(day) { 1 } }",
     "DAYS.each { |key, _| key = other; define_method(key) { 1 } }"].each { |loop| assert_equal [nil], names.(hash, loop), loop }
    assert_equal [nil], names.("{ \"last_day\" => 1, **more }", by_key)
    assert_equal [nil], names.("{ key => 1 }", by_key)
  end

  # The name of prepend as a value may be run anywhere. Where it is only
  # compared, or is an option of a method that no text defines, it is a word.
  def test_the_name_of_prepend_as_a_word_is_no_prepend
    held = ->(text) { Sigfactory::Redefined.definitions({ PATH => text }).any? { _1.owners.nil? && _1.names.nil? } }
    ["def go(node) = node[\"action\"] == \"prepend\"\n", "def go(node) = \"prepend\" != node\n", "def go(how) = %w[append prepend].include?(how)\n", "def go(app) = app.use(:metrics, instrument: :prepend)\n",
     "def go(how)\n  case how\n  when :append, \"prepend\" then 1\n  end\nend\n"].each { |text| refute held.(text), text }
    ["def go(app) = app.use(:metrics, :prepend)\n", "HOW = [:prepend]\n", "def use(kit, how:) = [Box, kit].inject(how)\ndef go(kit) = use(kit, how: :prepend)\n", "class Kit\n  def initialize(how:) = [Box, Loud].inject(how)\nend\ndef go = Kit.new(how: :prepend)\n",
     "def go(app) = app.use({ how: :prepend })\n", "def go(kit) = kit.send(:prepend)\n", "def go(kit) = kit.each(&Box.method(:prepend))\n", "def go(kit) = [Box, kit].reduce(:prepend)\n", "def go(how) = how == \"append\" ? \"prepend\" : how\n"].each { |text| assert held.(text), text }
    assert_equal [["Bell"], "prepend of Loud"], Sigfactory::Redefined.definitions({ PATH => "Bell.singleton_class.send(:prepend, Loud)\n" }).then { |(only, *rest)| rest.empty? && [only.owners, only.label] }
  end

  # A send of a computed name may be alias_method, which gives a definer
  # another name, but only with two names after it.
  def test_a_send_of_more_than_two_names_makes_no_alias
    any = ->(line) { !Sigfactory::Redefined.any_call({ PATH => "class Box\n  def go(how, a, b, *all, **options, &blk)\n    #{line}\n  end\nend\n" }).nil? }
    ["shelf.send(how, a, b)", "shelf.send(how, a, *all)", "shelf.send(how, a, b, **options)"].each { |line| assert any.(line), line }
    ["shelf.send(how, a)", "shelf.send(how, a, b, 1)", "shelf.send(how, *all, tag: 1)", "shelf.send(how, a, tag: 1, **options)", "shelf.send(how, a, { tag: 1 })", "shelf.send(how, *all, a, b, 1)"].each { |line| refute any.(line), line }
  end

  # A Bundler binstub loads `bin/bundle` beside it, through a local, and
  # its gem's executable: both are settled where nothing in the binstub
  # may set the local another way and `bin/bundle` is one of the texts.
  BINSTUB = <<~RUBY
    #!/usr/bin/env ruby
    ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)
    bundle_binstub = File.expand_path("bundle", __dir__)
    if File.file?(bundle_binstub)
      if File.read(bundle_binstub, 300) =~ /This file was generated by Bundler/
        load(bundle_binstub)
      else
        abort("Your `bin/bundle` was not generated by Bundler.")
      end
    end
    require "rubygems"
    require "bundler/setup"
    load Gem.bin_path("rake", "rake")
  RUBY

  def test_a_binstub_loads_only_its_bundle_and_its_gem
    box = "class Box\n  def x = 1\nend\n"
    bundle = "#!/usr/bin/env ruby\nrequire \"rubygems\"\n"
    texts = { PATH => box, "bin/rake" => BINSTUB, "bin/bundle" => bundle }
    assert_empty Sigfactory::Redefined.places(texts)
    refused = {
      "no bundle among the texts" => [BINSTUB, false],
      "the local written twice" => [BINSTUB.sub("if File.file?", "bundle_binstub = other\nif File.file?"), true],
      "a path of another directory" => [BINSTUB.sub("__dir__)\nif", "dir)\nif"), true],
      "a call outside the binstub's own" => [BINSTUB.sub("require \"rubygems\"", "tweak(bundle_binstub)"), true],
      "a block" => [BINSTUB.sub("require \"rubygems\"", "[1].each { }"), true],
      "binding" => [BINSTUB.sub("require \"rubygems\"", "binding.local_variable_set(:bundle_binstub, path)"), true],
      "a def" => [BINSTUB.sub("require \"rubygems\"", "def file? = 1"), true],
      "an alias of a runner as a call of the binstub's" => [BINSTUB, true, "class File\n  class << self\n    alias read eval\n  end\nend\n"]
    }
    refused.each do |label, (text, bundled, extra)|
      texts = { PATH => box, "bin/rake" => text }
      texts["bin/bundle"] = bundle if bundled
      texts["lib/patch.rb"] = extra if extra
      assert_includes Sigfactory::Redefined.places(texts).keys, [PATH, 2], label
    end
  end

  # Where the caller decides self: a class method a subclass runs, an
  # instance method `extend` lends a class, one of a subclass of Class.
  CALLER_SELF = {
    "class method on a subclass" => ["class Base\n  def self.mk = define_method(:x) { 2 }\nend\nclass Sub < Base\n  def x = 1\n  mk\nend\n", 5],
    "self.class in a superclass" => ["class Base\n  def go = self.class.define_method(:x) { 2 }\nend\nclass Sub < Base\n  def x = 1\nend\n", 5],
    "module method extended" => ["module Mk\n  def mk = define_method(:x) { 2 }\nend\nclass Box\n  extend Mk\n  def x = 1\n  mk\nend\n", 6],
    "reopened Class" => ["class Class\n  def mk = class_eval(\"def x = 2\")\nend\nclass Box\n  def x = 1\n  mk\nend\n", 5],
    "subclass of Module" => ["class Kind < Module\n  def mk = define_method(:x) { 2 }\nend\nclass Box\n  def x = 1\nend\n", 5],
    "concern class_methods" => ["module C\n  extend ActiveSupport::Concern\n  class_methods do\n    def mk = define_method(:x) { 2 }\n  end\nend\nclass Box\n  include C\n  def x = 1\n  mk\nend\n", 9]
  }.freeze

  def test_a_definer_whose_self_the_caller_decides_reaches_the_callers
    CALLER_SELF.each do |label, (text, line)|
      assert_includes places(text).keys, [PATH, line], label
    end
    unrelated = "class Base\n  def self.mk = define_method(:x) { 2 }\nend\nclass Other\n  def x = 1\nend\n"
    assert_empty places(unrelated)
  end

  # A method of Object, Kernel, or the top of a file runs on any class and on a
  # singleton class, where it defines class methods.
  def test_a_definer_that_every_object_answers_reaches_a_singleton_class
    box = "class Box\n  def self.x = 1\n  class << self\n    mk :x\n  end\nend\n"
    ["class Object\n  def mk(name) = define_method(name) { 2 }\nend\n", "module Kernel\n  def mk(name) = attr_accessor(name)\nend\n", "def mk(_name) = define_method(:x) { 2 }\n",
     "module Notes\n  def mk(name) = define_method(name) { 2 }\nend\nclass Object\n  include Notes\nend\n"].each do |definer|
      assert_includes places(definer + box).keys, [PATH, definer.lines.size + 2], definer
    end
    other = "class Object\n  def mk(name) = name\nend\n"
    assert_empty places(other + box)
  end

  # A method_missing that passes the missed call on as it came defines
  # what the call names, which counts where the call is written.
  def test_a_missed_call_passed_on_counts_where_it_is_written
    proxy = "class Box\n  def x = 1\nend\nclass Proxy\n  def method_missing(name, *args, **options, &block) = @target.__send__(name, *args, **options, &block)\nend\n"
    assert_empty places(proxy)
    called = proxy + "Proxy.new.define_method(:x) { 2 }\n"
    assert_includes places(called).keys, [PATH, 2]
    # Its own instance methods' calls on self reach the target too.
    inner = "class Box\n  def x = 1\nend\nclass Proxy\n  def method_missing(name, *args) = @target.send(name, *args)\n  def go = define_method(:x) { 2 }\nend\n"
    assert_includes places(inner).keys, [PATH, 2]
    mixed = "class Box\n  def x = 1\nend\nmodule Passing\n  def method_missing(name, *args) = @target.send(name, *args)\nend\nclass Proxy\n  include Passing\n  def go = define_method(:x) { 2 }\nend\n"
    assert_includes places(mixed).keys, [PATH, 2]
    changed = "class Box\n  def x = 1\nend\nclass Proxy\n  def method_missing(name, *args)\n    name = :define_method\n    @target.send(name, *args)\n  end\nend\n"
    assert_includes places(changed).keys, [PATH, 2]
    added = "class Box\n  def x = 1\nend\nclass Proxy\n  def method_missing(name, *args) = @target.send(name, :x, *args)\nend\n"
    assert_includes places(added).keys, [PATH, 2]
  end

  # A local that only ever holds a literal holds no module.
  def test_a_definer_on_a_literal_local_defines_nothing
    held = "class Box\n  def x = 1\n  def named(name)\n    a = [1]\n    a.attr_reader(:x)\n    a = \"t\"\n    a.public_send(name, \"s\")\n  end\nend\n"
    assert_empty places(held)
    # A symbol's block is made in C and carries no binding.
    symbol = "class Box\n  def x = 1\n  def named(name, rows)\n    a = [1]\n    a.public_send(name, \"s\")\n    rows.map(&:last)\n  end\nend\n"
    assert_empty places(symbol)
    # Code that runs before the read may set the local: a call that passes
    # text, an object, or a block, or one whose value is read (an alias of
    # Kernel#binding anywhere returns the def's binding), and an implicit
    # call such as `===`.
    [
      "    run { 1 }\n",
      "    run(&method(:puts))\n",
      "    binding.local_variable_set(:a, Box)\n",
      "    send(name)\n",
      "    instance_eval(name)\n",
      "    public_send(:instance_eval, name)\n",
      "    :instance_eval.to_proc.call(self, name)\n",
      "    name.call(self, name)\n",
      "    name[self, name]\n",
      "    yield self, name\n",
      "    @um.bind_call(self, name)\n",
      "    @kept = grab\n    helper\n",
      "    case name\n    when @m then nil\n    end\n",
      "    case name\n    in ^@m then nil\n    end\n",
      "    rescue_it rescue @m\n",
      "    b = name\n    b += name\n",
      "    `#{name}`\n"
    ].each do |exposed|
      text = "class Box\n  def x = 1\n  def named(name)\n    a = [1]\n#{exposed}    a.public_send(name, \"s\")\n  end\nend\n"
      assert_includes places(text).keys, [PATH, 2], exposed
    end
    rewritten = "class Box\n  def x = 1\n  def named(name, k)\n    a = [1]\n    a = k\n    a.public_send(name, \"s\")\n  end\nend\n"
    assert_includes places(rewritten).keys, [PATH, 2]
    shadowed = "class Box\n  def x = 1\n  def named(name, ks)\n    a = [1]\n    ks.each { |a| a.public_send(name, \"s\") }\n  end\nend\n"
    assert_includes places(shadowed).keys, [PATH, 2]
  end

  # A callback runs its block on an object, whose own method stands ahead of
  # the class's.
  def test_a_block_in_a_class_body_may_put_a_method_on_an_object
    kinds = "class Box\n  %s\n  def x = 1\nend\nclass Other\n  def x = 1\nend\n"
    ["before_go { define_singleton_method(:x) { 2 } }", "before_go { extend Kit }", "before_go { items.each { extend Kit } }"].each { assert_equal [[PATH, 3]], places(format(kinds, _1)).keys, _1 }
    ["included { extend Kit }", "Class.new { extend Kit }", "before_go { define_singleton_method(:y) { 2 } }"].each { assert_empty places(format(kinds, _1)), _1 }
    assert_equal [[PATH, 3]], places(format(kinds, "included { before_go { extend Kit } }")).keys
    assert_empty places("ActiveSupport.on_load(:active_record) { extend Kit }\ntask { extend Kit }\n" + format(kinds, ""))
  end
  # A module's instance method reaches the classes that extend it, and
  # any class where an extend the texts do not settle may lend it.
  def test_a_module_method_reaches_the_classes_that_extend_it
    kinds = "module Mk\n  def mk(name) = define_method(name) { 2 }\nend\nclass Box\n  extend Mk\n  def x = 1\nend\nclass Other\n  def x = 1\nend\n"
    assert_equal [[PATH, 6]], places(kinds).keys
    included = "module Mk\n  def mk(name) = define_method(name) { 2 }\nend\nmodule Both\n  include Mk\nend\nclass Box\n  extend Both\n  def x = 1\nend\nclass Other\n  def x = 1\nend\n"
    assert_equal [[PATH, 9]], places(included).keys
    lent = kinds + "def lend(object) = object.extend(Mk)\n"
    assert_empty [[PATH, 6], [PATH, 9]] - places(lent).keys
    hooked = kinds + "module Hook\n  def self.included(base)\n    base.extend(Mk)\n  end\nend\n"
    assert_empty [[PATH, 6], [PATH, 9]] - places(hooked).keys
    # Only an extend the texts prove counts; any other form lends.
    [
      "class Other\n  class << self\n    include Mk\n  end\nend\n",
      "Other.singleton_class.include(Mk)\n",
      "module Mk2\nend\nMk2.include(Mk)\nclass Other\n  extend Mk2\nend\n",
      "module Mk2\n  send(:include, Mk)\nend\nclass Other\n  extend Mk2\nend\n",
      "Al = Mk\nclass Other\n  extend Al\nend\n",
      "Other.send(:extend, Mk)\n"
    ].each do |tail|
      assert_includes places(kinds + tail).keys, [PATH, 9], tail
    end
  end

  def test_another_name_or_owner_keeps_the_def
    KEPT.each do |label, text|
      assert_empty whole { places(text) }, label
    end
  end

  # Active Support prepends the class methods of a concern to the singleton
  # class of what the concern is prepended to.
  def test_a_prepended_concern_puts_its_class_methods_ahead
    box = "class Box\n  def self.x = 1\nend\n"
    ["Box.prepend(M)", "hook { |kind| kind.prepend M }", "class Box\n  prepend M\nend"].each do |code|
      {
        "class_methods do\n    def x = 2\n  end" => true, "module ClassMethods\n    def x = 2\n  end" => true,
        "module ClassMethods\n    include Kit\n  end" => true, "class_methods do\n    define_method(NAME) { 2 }\n  end" => true,
        "class_methods(&BODY)" => true, "ClassMethods = Kit" => true, "class_methods do\n    private\n    def y = 2\n  end" => false,
        "module ClassMethods\n    def y = 2\n  end" => false
      }.each do |body, replaced|
        text = "#{box}module M\n  extend ActiveSupport::Concern\n  #{body}\nend\n#{code}\n"
        assert_equal replaced, whole { places(text) }.key?([PATH, 2]), "#{body} with #{code}"
      end
      text = "#{box}module N\n  class_methods do\n    def x = 2\n  end\nend\nmodule M\n  include N\nend\n#{code}\n"
      assert_includes whole { places(text) }.keys, [PATH, 2], code
    end
  end

  # A text may mix a module into the one that Active Support makes for the
  # class_methods block.
  def test_a_module_mixed_into_the_class_methods_of_a_concern
    text = "class Box\n  def self.x = 1\nend\nmodule Kit\n  def x = 2\nend\nmodule M\n  extend ActiveSupport::Concern\n  class_methods do\n    def y = 2\n  end\nend\nBox.prepend(M)\n"
    assert_empty whole { places(text) }
    ["M::ClassMethods.include(Kit)", "def go = ::M::ClassMethods.include(::Kit)", "M::ClassMethods.prepend(Lib)", "module M\n  ClassMethods.include(Kit)\nend"].each do |code|
      # A module that no text defines may put any name ahead of the block's def.
      expected = code.include?("prepend(Lib)") ? [[PATH, 2], [PATH, 10]] : [[PATH, 2]]
      assert_equal expected, whole { places("#{text}#{code}\n") }.keys, code
    end
  end

  # What each class of a written list gets goes into no other module. Where
  # the text does not settle what the parameter holds, it may be any.
  def test_a_module_put_into_each_class_of_a_list
    text = "class Box\n  def x = 1\nend\nmodule Kit\n  def x = 2\nend\nmodule M\n  def y = 2\nend\nBox.prepend(M)\n"
    ["[Tin, Out::Lid].each { |kind| kind.include Kit }", "[Tin].each do |kind|\n  kind.include(Kit)\n  kind.before_action :y\nend",
     "Out::Lid.class_eval do\n  before_action :y\n  include Kit\nend", "Tin.class_exec { self.include(Kit) }"].each do |code|
      assert_empty whole { places("#{text}#{code}\n") }, code
    end
    ["[Tin, M].each { |kind| kind.include Kit }", "[Tin, row].each { |kind| kind.include Kit }", "[*KINDS].each { |kind| kind.include Kit }", "KINDS.each { |kind| kind.include Kit }",
     "[Tin].each { |kind| other.include Kit }", "[Tin].each { |kind, other| other.include Kit }", "[Tin].each { |kind| kind = row; kind.include Kit }", "[Tin].each { |kind| run(binding); kind.include Kit }",
     "[Tin].map { |kind| kind.include Kit }", "[Tin].each { |kind| run { |kind| kind.include Kit } }",
     "M.class_eval { include Kit }", "kind.class_eval { include Kit }", "Tin.class_eval { run { include Kit } }", "Tin.instance_exec(M) { |kind| kind.include Kit }", "Tin.class_exec(M) { |kind| kind.include Kit }"].each do |code|
      assert_includes whole { places("#{text}#{code}\n") }.keys, [PATH, 2], code
    end
  end

  # A new class goes into nothing, so what it includes reaches no other one.
  # Another `new` may give back a module that is put ahead of the class.
  def test_a_new_class_that_includes_a_module
    text = "class Box\n  def x = 1\nend\nmodule Kit\n  def x = 2\nend\nmodule M\n  def y = 2\nend\npick.prepend(M)\n"
    ["Class.new.include(Kit)", "def go = ::Class.new(Box).include(::Kit)", "Class.new.include(Lib)", "class Pages\n  def new = 1\n  def self.new = super\nend\nClass.new.include(Kit)",
     "module F\n  def self.new = 1\nend\nClass.new.include(Kit)", "load Gem.bin_path(\"rake\", \"rake\")\nClass.new.include(Kit)", "hook { extend M }\nClass.new.include(Kit)",
     # Class has a `new` of its own, ahead of what every object gets.
     "include Lib\nClass.new.include(Kit)", "class Module\n  def new = M\nend\nClass.new.include(Kit)", "def new = M\nClass.new.include(Kit)"].each { |code| refute_includes whole { places("#{text}#{code}\n") }.keys, [PATH, 2], code }
    ["class Pages\n  class Class\n    def self.new = M\n  end\n  def go = Class.new.include(::Kit)\nend", "class Pages < Lib\n  def go = Class.new.include(::Kit)\nend", "Other.new.include(Kit)"].each do |code|
      assert_includes whole { places("#{text}#{code}\n") }.keys, [PATH, 2], code
    end
    ["module F\n  def new = M\nend\n::Class.singleton_class.prepend(F)", "module F\n  def new = M\nend\nClass.extend(F)", "class Class\n  def new = M\nend", "class Module\n  def self.new = M\nend", "def Class.new = M", "def Object.new = M", "Class.prepend(Lib)",
     "Class = Other", "Class.extend(Lib)", "class Class\n  extend Lib\nend", "class Object\n  extend Lib\nend", "hook { extend Lib }", "Class.singleton_class.include(Lib)", "Lib.extend_object(Class)", "row.extend(Lib)", "Class.define_singleton_method(:new) { M }", "class << Class\n  alias new itself\nend"].each do |code|
      assert_includes whole { places("#{text}#{code}\nClass.new.include(Kit)\n") }.keys, [PATH, 2], code
      assert_includes whole { places("#{text}#{code}\nClass.new.include(row)\n") }.keys, [PATH, 2], code
    end
  end

  # A gem's module that the text opens again has names the text does not
  # show, and no booted app says which modules those are.
  def test_a_prepend_on_an_unknown_receiver_puts_any_name_ahead_outside_an_app
    ["prepend on a receiver the text does not name", "prepend on self in the block of a hook", "prepend of a concern in the block of a hook"].each do |label|
      assert_equal [[PATH, 2]], places(KEPT.fetch(label)).keys, label
    end
    assert_empty places(KEPT.fetch("prepend of a module without the name"))
  end

  # A module made from plain defs in a local puts only their names ahead,
  # wherever a block prepends it.
  def test_a_new_module_in_a_local_puts_only_its_defs_ahead
    refute_includes places("class Box\n  def x = 1\nend\nhook do\n  fns = Module.new do\n    private\n    def y = super\n  end\n  on_load { prepend fns }\nend\n").keys, [PATH, 2]
  end

  # A prepend on self under a header written as a path reaches the class
  # the header opens, and a new module made in place only its own defs.
  def test_a_prepend_on_self_under_a_path_header_reaches_that_class
    refute_includes places("class Box\n  def x = 1\nend\nclass Lib::Crate\n  prepend Helpers\nend\n").keys, [PATH, 2]
    refute_includes places("class Box\n  def x = 1\nend\nCrate.prepend(Module.new { def y = 2 })\n").keys, [PATH, 2]
    assert_includes places("class Box\n  def x = 1\nend\nobj.prepend(Module.new { def x = 2 })\n").keys, [PATH, 2]
  end

  # A run on a receiver that cannot hold a template the texts made runs
  # no template, beside one that does.
  def test_only_a_receiver_that_holds_a_template_runs_one
    labels = Sigfactory::Redefined.definitions({ PATH => "ERB.new(code).result\naround { |example| example.run }\n" }).map(&:label)
    assert_equal ["result of a template"], labels.grep(/template/)
  end

  # A class_eval of a string a class method interpolates with its
  # parameter defines what each literal argument of its calls makes of
  # the string, and nothing else.
  MACRO = "class Base\n  def self.has_note(name)\n    class_eval <<-CODE, __FILE__, __LINE__ + 1\n      def \#{name} = notes[:\#{name}]\n      def \#{name}? = !\#{name}.nil?\n    CODE\n  end\nend\n"

  def macro_places(text) = Sigfactory::Redefined.places({ PATH => text })

  def test_a_string_macro_defines_the_names_its_literal_arguments_make
    text = "class Box < Base\n  def x = 1\n  def body? = false\n  has_note :body\nend\n#{MACRO}"
    refute_includes macro_places(text).keys, [PATH, 2]
    assert_includes macro_places(text).keys, [PATH, 3]
    # A default that is a literal runs no code before the string.
    refute_includes macro_places(text.sub("has_note(name)", "has_note(name, extra = [nil, 1], some: { a: :b })")).keys, [PATH, 2]
    # A call that passes nothing reaches neither the name nor the frame.
    refute_includes macro_places(text.sub("has_note(name)", "has_note(name, extra = LIMIT, some: some_by_default)")).keys, [PATH, 2]
  end

  # The string runs on the class whose body calls the macro, and a call
  # from another place leaves open which class that is.
  def test_a_string_macro_defines_on_the_class_that_calls_it
    text = "class Tin < Base\n  def body = 1\nend\nclass Box < Base\n  has_note :body\nend\n#{MACRO}"
    assert_empty macro_places(text)
    assert_empty macro_places(text.sub("  has_note :body", "  self.has_note(:body) if ready"))
    ["  Tin.has_note :body", "  run { has_note :body }", "  def self.go = has_note(:body)", "  class << self\n    has_note :body\n  end"].each do |call|
      assert_equal [[PATH, 2]], macro_places(text.sub("  has_note :body", call)).keys, call
    end
    assert_equal [[PATH, 2]], macro_places(text.sub("Box < Base", "Tin < Base")).keys
  end

  def test_a_string_macro_the_texts_may_reach_otherwise_defines_any_name
    box = "class Box < Base\n  def x = 1\n  has_note :body\nend\n"
    {
      "a call in a string an eval runs" => "#{box}eval(\"Box.has_note(:x)\")\n#{MACRO}",
      "a call in a string class_eval runs" => "#{box}Box.class_eval(\"has_note(:x)\")\n#{MACRO}",
      "a computed argument" => "#{box}class Crate < Base\n  has_note field\nend\n#{MACRO}",
      "a send of its name" => "#{box}Crate.send(:has_note, :title)\n#{MACRO}",
      "a send of a computed name with one argument" => "#{box}Crate.public_send(op, value)\n#{MACRO}",
      "a method object of a computed name" => "#{box}Crate.method(op)\n#{MACRO}",
      "a splat" => "#{box}class Crate < Base\n  has_note(*fields)\nend\n#{MACRO}",
      "another def of the name" => "#{box}class Other\n  def self.has_note(name) = nil\nend\n#{MACRO}",
      "another interpolation" => "#{box}class Base\n  def self.has_note(name)\n    class_eval \"def \#{name}\#{suffix} = 1\"\n  end\nend\n",
      "a condition around it" => "#{box}class Base\n  def self.has_note(name)\n    class_eval \"def \#{name} = 1\" if ready\n  end\nend\n",
      "a parameter written again" => "#{box}class Base\n  def self.has_note(name)\n    name = name.to_s.upcase\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that writes the parameter" => "#{box}class Base\n  def self.has_note(name, extra = (name = :x))\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a keyword default that writes it" => "#{box}class Base\n  def self.has_note(name, extra: (name = :x))\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that changes the string it holds" => "#{box}class Base\n  def self.has_note(name, extra = name.replace('x'))\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that calls a method with it" => "#{box}class Base\n  def self.has_note(name, extra = [turn(name)])\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default in a hash that runs code" => "#{box}class Base\n  def self.has_note(name, extra = { a: binding })\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that writes through the one before it" => "#{box}class Base\n  def self.has_note(name, extra = frame, more = extra.local_variable_set(:name, :x))\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that hands a block" => "#{box}class Base\n  def self.has_note(name, extra = some { name = :x })\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a default that runs code before a constant path" => "#{box}class Base\n  def self.has_note(name, extra = (turn(name); Object)::String)\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a binding that sets the parameter first" => "#{box}class Base\n  def self.has_note(name)\n    binding.local_variable_set(:name, :x)\n    class_eval \"def \#{name} = 1\"\n  end\nend\n",
      "a to_proc of a computed name" => "#{box}%w[has note].join(\"_\").to_sym.to_proc.call(Box, :x)\n#{MACRO}",
      "a block argument of a computed name" => "#{box}def run(name) = [Box].each(&name)\n#{MACRO}",
      "a block parameter the def writes" => "#{box}def run(&block)\n  block = :has_note\n  [Box].each(&block)\nend\n#{MACRO}"
    }.each do |label, text|
      assert_includes macro_places(text).keys, [PATH, 2], label
    end
  end

  ATTACHED_SENDS = <<~RUBY
    class Leaf < ApplicationRecord
      def copied(leafable)
        leafable.dup.tap do |new|
          leafable.attachment_reflections.each do |name, _|
            new.send(name).attach(leafable.send(name).blob)
          end
        end
      end
    end
  RUBY
  ATTACHED = { "app/models/picture.rb" => "class Picture < ApplicationRecord\n  has_one_attached :image\nend\n" }.freeze

  def test_a_send_of_a_key_of_attachment_reflections_sends_the_attachment_names
    names = %w[cover image]
    assert_equal({ [PATH, 5] => names }, Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS, **ATTACHED }, names))
    assert_equal({ [PATH, 5] => names }, Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS.sub(".each do |name, _|", ".each_key do |name|") }, names))
    assert_equal({ [PATH, 5] => names }, Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS.sub(".each do |name, _|", ".keys.each do |name|") }, names))
    assert_empty Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS }, [])
    plain = "module Finder\n  def found(name) = instance_variable_set(\"@\#{name}\", 1)\nend\n"
    assert_equal({ [PATH, 5] => names }, Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS, "app/x.rb" => plain }, names, Set["Finder"]))
    {
      "one parameter, which takes the pair" => { PATH => ATTACHED_SENDS.sub("|name, _|", "|name|") },
      "the key written" => { PATH => ATTACHED_SENDS.sub("new.send(name)", "name = other\n      new.send(name)") },
      "another hash" => { PATH => ATTACHED_SENDS.sub("leafable.attachment_reflections.each", "leafable.reflections.each") },
      "a binding" => { PATH => "#{ATTACHED_SENDS}binding\n" },
      "a write of the class attribute" => { PATH => "#{ATTACHED_SENDS}Leaf.attachment_reflections = {}\n" },
      "the hash changed in place" => { PATH => "#{ATTACHED_SENDS}Leaf.attachment_reflections.merge!(\"x\" => 1)\n" },
      "the hash handed on" => { PATH => "#{ATTACHED_SENDS}keep(Leaf.attachment_reflections)\n" },
      "the reader named as a value" => { PATH => "#{ATTACHED_SENDS}Leaf.public_send(:attachment_reflections)\n" },
      "a def of the reader" => { PATH => "#{ATTACHED_SENDS}class Leaf\n  def attachment_reflections = {}\nend\n" },
      "the record's variable" => { PATH => "#{ATTACHED_SENDS}class Leaf\n  def reset = @attachment_reflections = {}\nend\n" },
      "a variable set by a computed name" => { PATH => "#{ATTACHED_SENDS}class Leaf\n  def set(name) = instance_variable_set(name, {})\nend\n" },
      "a computed name on self of a module a record may mix in" => { PATH => ATTACHED_SENDS, "app/x.rb" => "module Finder\n  def found(name) = instance_variable_set(\"@\#{name}\", 1)\nend\n" },
      "an attachment declared in a method" => { PATH => "#{ATTACHED_SENDS}class Leaf\n  def self.later = has_one_attached(:cover)\nend\n" },
      "an attachment declared in a block a load does not run" => { PATH => "#{ATTACHED_SENDS}class Leaf\n  after_save { self.class.has_many_attached :files }\nend\n" },
      "a module that declares one mixed in later" => { PATH => ATTACHED_SENDS, "app/y.rb" => "module Covered\n  extend ActiveSupport::Concern\n  included do\n    has_one_attached :cover\n  end\nend\nclass Box\n  def self.covered = include(Covered)\nend\n" }
    }.each do |label, texts|
      assert_nil Sigfactory::Redefined.attachment_sends(texts, names)[[PATH, 5]], label
    end
    concern = "module Covered\n  extend ActiveSupport::Concern\n  included do\n    has_one_attached :cover\n  end\nend\n"
    assert_equal({ [PATH, 5] => names }, Sigfactory::Redefined.attachment_sends({ PATH => ATTACHED_SENDS, "app/y.rb" => concern }, names), "an included block runs as the module is mixed in at load")
  end

  INTERPOLATED = <<~RUBY
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            1
          end
          def \#{name}?
            true
          end
        CODE
      end
      def x = 1
      def text = 2
    end
    Box.has_markup :text
  RUBY

  # The literal call settles the macro: only the name its argument makes
  # is replaced.
  def test_string_macros_read_an_interpolated_heredoc
    assert_equal({ ["lib/box.rb", 13] => "a def in a string at lib/box.rb:3 may replace it" }, places(INTERPOLATED))
  end

  def test_a_computed_call_of_the_macro_leaves_the_eval_open
    text = INTERPOLATED.sub("Box.has_markup :text", "Box.has_markup key")
    found = places(text)
    assert_equal [["lib/box.rb", 2], ["lib/box.rb", 12], ["lib/box.rb", 13]], found.keys.sort
  end

  def test_a_computed_send_with_an_argument_leaves_the_eval_open
    text = INTERPOLATED.sub("Box.has_markup :text", "Box.public_send(meth, :text)")
    found = places(text)
    assert_equal [["lib/box.rb", 2], ["lib/box.rb", 12], ["lib/box.rb", 13]], found.keys.sort
  end

  def test_an_instance_send_of_the_name_alone_does_not_open_the_eval
    text = INTERPOLATED.sub("Box.has_markup :text", "Box.has_markup :text\nBox.new.public_send(name)")
    found = places(text)
    assert_equal({ ["lib/box.rb", 13] => "a def in a string at lib/box.rb:3 may replace it" }, found)
  end

  def test_a_body_interpolation_that_is_not_the_parameter_leaves_the_eval_open
    text = INTERPOLATED.sub("      def \#{name}\n        1\n      end", "      def \#{name}\n        \#{code}\n      end")
    found = places(text)
    assert_equal [["lib/box.rb", 2], ["lib/box.rb", 12], ["lib/box.rb", 13]], found.keys.sort
  end

  def test_a_send_of_a_literal_name_is_read_as_the_call
    [":define_singleton_method, :x", ":redefine_method, :x", ":class_attribute, :x", ":delegate, :x, to: :y", ":alias_attribute, :x, :y"].each do |given|
      %w[send public_send __send__ try].each do |by|
        assert places("class Box; def self.x = 1; def x = 1; end\nBox.#{by}(#{given})").any?, "#{by} #{given}"
      end
    end
    %w[Box.redefine_method(:x)\ {\ 1\ } Box.try(name,\ :x) go\ =\ Box.method(:class_attribute)].each do |call|
      assert places("class Box; def x = 1; end\n#{call}").any?, call
    end
    assert_empty places("class Box; def x = 1; end\nBox.try(:y, :x)")
  end

  def test_forwardable_replaces_the_names_it_is_given
    box = "class Box; def x = 1; def self.x = 1; end\n"
    ["def_delegators :@a, :x", "def_delegators :@a, *NAMES", "def_delegators(*GIVEN)", "def_delegator :@a, :x", "def_delegator :@a, :y, :x",
     "def_instance_delegators :@a, :y, :x", "def_single_delegator :A, :x", "instance_delegate x: :@a", "instance_delegate [:y, :x] => :@a",
     "instance_delegate given", "delegate x: :@a", "single_delegate(**given)", "send(:def_delegator, :@a, :x)"].each do |call|
      assert places("#{box}Box.#{call}").key?([PATH, 1]), call
      assert places("class Box; def x = 1; #{call}; end").key?([PATH, 1]), call
    end
    ["def_delegators :x, :y", "def_delegator :@a, :x, :y", "instance_delegate y: :x"].each { assert_empty places("#{box}Box.#{_1}"), _1 }
  end

  # A method object of a computed name may be alias_method's, so every call
  # of the texts may define any method. The calls are no cause to change:
  # the reason names the method objects, and three of them at most.
  def test_a_reason_names_what_makes_any_call_a_definer_and_not_the_calls
    box = "class Box\n  def x = 1\nend\nputs 1\nputs 2\n"
    ending = "may give any name to a method that defines methods or runs code"
    one = { "lib/box.rb" => box, "lib/look.rb" => "Box.instance_method(NAME)\n" }
    assert_equal "lib/look.rb:1 #{ending}", Sigfactory::Redefined.any_call(one)
    assert_equal ["lib/look.rb:1 #{ending}, so any call may replace it or a method it calls"], Sigfactory::Redefined.places(one).values

    many = one.merge("lib/look.rb" => "Box.instance_method(NAME)\n" * 5)
    assert_equal "lib/look.rb:1, lib/look.rb:2, lib/look.rb:3 (the first 3 of 5 places) #{ending}", Sigfactory::Redefined.any_call(many)
    assert_nil Sigfactory::Redefined.any_call({ "lib/box.rb" => box })
  end

  def test_an_interpolated_instance_eval_stays_any_name
    text = INTERPOLATED.sub("    class_eval <<-CODE", "    instance_eval <<-CODE")
    found = places(text)
    assert_equal [["lib/box.rb", 2], ["lib/box.rb", 12], ["lib/box.rb", 13]], found.keys.sort
  end

  def test_an_interpolated_eval_the_texts_may_reach_otherwise_stays_any_name
    {
      "a computed to_proc" => INTERPOLATED + %(%w[has markup].join("_").to_sym.to_proc.call(Box, :x)\n),
      "a block argument of a computed name" => INTERPOLATED + %([:x].each(&Box.method(%w[has markup].join("_")))\n),
      "a binding that sets the parameter first" =>
        INTERPOLATED.sub("    class_eval <<-CODE", "    binding.local_variable_set(:name, :x)\n    class_eval <<-CODE"),
      "a parameter the def writes" => INTERPOLATED.sub("    class_eval <<-CODE", "    name = :x if false\n    class_eval <<-CODE")
    }.each do |shape, text|
      assert_operator places(text).size, :>=, 3, shape
    end
  end

  def test_class_eval_with_a_file_and_line_still_reads_the_interpolated_string
    text = INTERPOLATED.sub("    class_eval <<-CODE", "    class_eval <<-CODE, __FILE__, __LINE__ + 1")
    found = places(text)
    assert_equal({ ["lib/box.rb", 13] => "a def in a string at lib/box.rb:3 may replace it" }, found)
  end

  # The names of the macros whose every call the texts show.
  def macros(text) = Sigfactory::Redefined.macro_calls([["a.rb", Prism.parse(text).value]]).keys

  def test_a_macro_that_may_be_called_with_no_call_in_sight_is_none
    mk = "class Pic\n  def self.mk(name) = class_eval(name)\n  mk :other\nend\n"
    assert_equal [:mk], macros(mk)
    ["Pic.try(NAME, 1)", "[Pic, 1].inject(NAME)", "[Pic].reduce(1, NAME)", "[Pic].reduce(1, NAME) { nil }", "[Pic, 1].reduce(NAME, &nil)", "Pic.send(:try, NAME, 1)", "Pic.send(*LIST)", "Pic.send(:public_send, NAME, 1)",
     "Class.new(Pic).define_singleton_method(NAME) { super(1) }", "Pic.singleton_class.alias_method(:go, NAME)"].each do |call|
      assert_empty macros("#{mk}#{call}\n"), call
    end
    ["Pic.try(NAME)", "Pic.send(:public_send, NAME)", "Pic.define_method(NAME) { super(1, 2) }", "[1].inject(0) { |sum, each| sum + each }", "[1].inject(:+)", "Pic.alias_method(:go, :other)"].each do |call|
      assert_equal [:mk], macros("#{mk}#{call}\n"), call
    end
    %w[[] === made= method_missing const_missing inherited coerce call].each do |name|
      assert_empty macros("class Pic\n  def self.#{name}(name) = class_eval(name)\nend\n"), name
    end
  end
end
