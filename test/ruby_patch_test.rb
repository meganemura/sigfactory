# frozen_string_literal: true

require "test_helper"

# Plain Steep on what a library mixes into a class or module of Ruby's
# own. RBS gives a module that names no self type Object for one, and
# counts a module's self type among its ancestors, so not every mixin can
# be written. Each one that is written leaves the signatures valid: a
# signature that is not stops the checker before it reads the app.
class RubyPatchTest < Minitest::Test
  Facts = Sigfactory::Facts

  def method_fact(name) = Facts::Method.new(name: name, singleton: false, visibility: "public", parameters: [])

  # A module no signature declares, as Reflect reports one: under
  # BasicObject when Object itself mixes it in.
  def outside(name, self_type, method)
    Facts::Namespace.new(name: name, kind: "module", superclass: nil, includes: [], extends: [], self_type: self_type, constants: [], record: nil, url_helpers: nil,
                         generated_methods: [], mailer_prefixes: [], mailer_actions: [], prepends: [], gem_methods: [], defined_methods: [method_fact(method)])
  end

  def patch(name, kind, includes, methods = [])
    Facts::Patch.new(name: name, kind: kind, library: nil, includes: includes, extends: [], prepends: [], defined_methods: [], library_methods: methods.map { method_fact(_1) },
                     ruby: true, ancestors: [name], superclasses: [name], extended: [])
  end

  def facts
    patches = [patch("Object", "class", %w[Greeting Comparable]), patch("String", "class", %w[Greeting Shouting]), patch("Enumerable", "module", %w[Shouting], %w[excluding])]
    Shop.facts.with(
      patches: (Shop.facts.patches.reject { |old| patches.any? { _1.name == old.name } } + patches).sort_by(&:name),
      namespaces: (Shop.facts.namespaces + [outside("Greeting", "BasicObject", "greet"), outside("Shouting", nil, "shout")]).sort_by(&:name)
    )
  end

  # Object takes a module that stands under BasicObject, as Kernel does,
  # and every object then answers it. A module that a signature declares
  # stands under Object, so Object does not take it: each would be the
  # other's ancestor.
  def test_object_takes_the_modules_that_stand_under_basic_object
    files = Sigfactory::Signatures.of(facts, Shop.declarations, []).to_h
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::Object\n  include ::Greeting\nend\n", files.fetch("object.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}module ::Greeting : ::BasicObject\n  def greet: () ?{ (?) -> untyped } -> untyped\nend\n", files.fetch("greeting.rbs")
  end

  # Another class takes an ordinary module, and leaves the one it has
  # through Object already. A module that names its self, as Enumerable
  # names what answers each, takes the methods and no module.
  def test_a_class_takes_an_ordinary_module_and_a_module_with_a_self_type_takes_none
    files = Sigfactory::Signatures.of(facts, Shop.declarations, []).to_h
    assert_equal "#{Sigfactory::Signatures::HEADER}class ::String\n  include ::Shouting\nend\n", files.fetch("string.rbs")
    assert_equal "#{Sigfactory::Signatures::HEADER}module ::Enumerable[unchecked out E]\n  def excluding: () ?{ (untyped) -> untyped } -> untyped\nend\n", files.fetch("enumerable.rbs")
  end

  def test_the_signatures_stay_valid_and_ruby_stays_closed_to_other_names
    found = Probe.check(<<~PROBE, rbs: "class Probe\n  def run: () -> untyped\nend\n", facts: facts).map(&:to_s)
      class Probe
        def run
          Object.new.greet
          "a".greet
          "a".shout
          [1].excluding
          Object.new.gret
          "a".shot
          [1].excludng
        end
      end
    PROBE
    assert_equal ["app/probe.rb:7:15: [error] Type `::Object` does not have method `gret`",
                  "app/probe.rb:8:8: [error] Type `::String` does not have method `shot`",
                  "app/probe.rb:9:8: [error] Type `::Array[::Integer]` does not have method `excludng`"], found
  end

  # Active Support's Kernel#suppress and ERB::Util's json_escape are private
  # methods that code calls with no receiver.
  def test_a_library_method_that_module_function_made_is_called_with_no_receiver
    kernel = Shop.facts.patches.find { _1.name == "Kernel" }
    assert_equal %w[private], kernel.library_methods.select { _1.name == "suppress" && !_1.singleton }.map(&:visibility)
    found = Probe.check(<<~PROBE, rbs: "class Probe\n  include ERB::Util\n  def run: () -> untyped\nend\n", facts: Shop.facts).map(&:to_s)
      class Probe
        def run
          suppress(ArgumentError) { 1 }
          silence_warnings { 1 }
          json_escape("a")
          supress(ArgumentError) { 1 }
          jsn_escape("a")
        end
      end
    PROBE
    assert_equal ["app/probe.rb:6:4: [error] Type `::Probe` does not have method `supress`",
                  "app/probe.rb:7:4: [error] Type `::Probe` does not have method `jsn_escape`"], found
  end

  # Signatures that give a class under its old name as an alias, as rbs 4.4
  # gives Monitor. The booted app still calls the class by the old name.
  MOVED = <<~RBS
    module Lantern
      class Glass
        def shine: () -> Integer
      end
    end
    class Lamp = Lantern::Glass
    module Wicks = Lantern
    class Probe
      def run: (Lamp lamp) -> untyped
    end
  RBS

  # RBS refuses a second declaration of an alias, and the checker then reads
  # no file at all, so what a library adds is on the class itself. The
  # method that the class declares under its new name is not written again.
  def test_what_a_library_adds_to_an_aliased_class_is_on_the_class_itself
    found = Probe.check(<<~PROBE, rbs: MOVED, facts: patched_with(patch("Lamp", "class", [], %w[shine flicker]), patch("Wicks", "module", [], %w[trim]))).map(&:to_s)
      class Probe
        def run(lamp)
          lamp.flicker
          lamp.shine.succ
          lamp.shine.sucd
          lamp.flickr
        end
      end
    PROBE
    assert_equal ["app/probe.rb:5:15: [error] Type `::Integer` does not have method `sucd`",
                  "app/probe.rb:6:9: [error] Type `::Lantern::Glass` does not have method `flickr`"], found
  end

  # The app's own code may open the class by its old name too.
  def test_the_apps_own_methods_on_an_aliased_class_are_on_the_class_itself
    found = Probe.check(<<~PROBE, rbs: MOVED, facts: patched_with, outlined: true).map(&:to_s)
      class Lamp
        def glow = 1
      end
      class Probe
        def run(lamp)
          lamp.glow
          lamp.glw
        end
      end
    PROBE
    assert_equal ["app/probe.rb:7:9: [error] Type `::Lantern::Glass` does not have method `glw`"], found
  end

  # An alias of a class that no signature declares names nothing to add to.
  def test_an_alias_of_an_undeclared_class_takes_nothing_and_says_why
    declared = declarations("class Lamp = Lantern::Glass\n")
    given = patched_with(patch("Lamp", "class", [], %w[flicker]))
    refute Sigfactory::Signatures.of(given, declared, []).to_h.key?("lamp.rbs")
    assert_equal ["a signature declares it as an alias of a class or module that no signature declares, so sigfactory writes nothing for it"],
                 Sigfactory::Signatures.untyped(given, declared, []).filter_map { |entry| entry.last.reason if entry.first == "Lamp" }
  end

  # The app cannot change a line that sigfactory writes, and its own line on
  # a deprecated class is still a finding.
  def test_a_deprecated_class_is_reported_where_the_app_names_it_alone
    rbs = "%a{deprecated: Use Lantern}\nclass Candle\nend\nclass Probe\n  def run: (Candle candle) -> untyped\nend\n"
    found = Probe.check(<<~PROBE, rbs: rbs, facts: patched_with(patch("Candle", "class", [], %w[melt]))).map(&:to_s)
      class Probe
        def run(candle) = candle.melt
      end
    PROBE
    assert_equal ["sig/probe.rbs"], found.map { _1[/\A[^:]+/] }.uniq
    assert(found.all? { _1.include?("Type `::Candle` is deprecated: Use Lantern") })
  end

  def patched_with(*patches) = Shop.facts.with(patches: (Shop.facts.patches + patches).sort_by(&:name))

  def declarations(text) = Sigfactory::Declarations.new.absorb(Shop.declarations.entries).add(Sigfactory::Declarations.parse(RBS::Buffer.new(name: "a.rbs", content: text)).last)
end
