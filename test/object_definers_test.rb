# frozen_string_literal: true

require "test_helper"

class ObjectDefinersTest < Minitest::Test
  def test_narrows_typed_receiver_to_its_family_and_leaves_unrelated_classes
    text = <<~RUBY
      class Store
        def read = "kept"
      end
      class SubStore < Store
        def read = "sub"
      end
      class Note
        def read = "tea"
        def label = read
      end
      class CacheTest
        def test_miss
          store = Store.new
          store.define_singleton_method(:read) { nil }
          store.read
        end
      end
    RUBY
    texts = { "lib/app.rb" => text }
    defs = Sigfactory::Redefined.definitions(texts)
    open_def = defs.find { _1.label == "define_singleton_method" }
    refute_nil open_def
    assert_nil open_def.owners

    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil, "SubStore" => "Store", "Note" => nil, "CacheTest" => nil },
      modules: Set.new,
      mixins: {}
    )
    observed = [
      Sigfactory::Parameters::Call.new(
        path: "lib/app.rb", line: open_def.line, name: "define_singleton_method",
        kind: "typed", receiver: "lvar", receiver_type: "::Store",
        reached: ["::Kernel#define_singleton_method"], arguments: [["sym", "::Symbol"]],
        keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
      )
    ]
    world = Sigfactory::ObjectDefiners.scan_world(texts)
    narrowed = Sigfactory::ObjectDefiners.narrow(
      defs, observed, texts,
      hierarchy:,
      lineage_of: ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { false }) },
      world:
    )

    refute_same defs, narrowed
    after = narrowed.find { _1.label == "define_singleton_method" }
    assert_includes after.owners, "Store"
    assert_includes after.owners, "SubStore"
    assert_includes after.owners, "Object"
    assert_includes after.owners, "BasicObject"
    assert_includes after.owners, "Kernel"
    refute_includes after.owners, "Note"
    assert_equal false, after.singleton

    reasons = Sigfactory::ClosedWorld.replaceable_defs(texts, among: narrowed)
    assert_includes reasons.keys, ["lib/app.rb", 2]
    assert_includes reasons.keys, ["lib/app.rb", 5]
    refute_includes reasons.keys, ["lib/app.rb", 8]
  end

  def test_keeps_open_when_same_line_mixes_literal_and_send_definer
    text = <<~RUBY
      class Store
        def other = 1
      end
      class Note
        def read = "ok"
      end
      store = Store.new
      note = Note.new
      store.define_singleton_method(:other) { 2 }; note.send(:define_singleton_method, :read) { nil }
    RUBY
    texts = { "lib/app.rb" => text }
    defs = Sigfactory::Redefined.definitions(texts)
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil, "Note" => nil },
      modules: Set.new,
      mixins: {}
    )
    observed = [
      Sigfactory::Parameters::Call.new(
        path: "lib/app.rb", line: 9, name: "define_singleton_method",
        kind: "typed", receiver: "lvar", receiver_type: "::Store",
        reached: ["::Kernel#define_singleton_method"], arguments: [["sym", "::Symbol"]],
        keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
      )
    ]
    narrowed = Sigfactory::ObjectDefiners.narrow(
      defs, observed, texts,
      hierarchy:,
      lineage_of: ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { false }) },
      world: Sigfactory::ObjectDefiners.scan_world(texts)
    )

    assert_same defs, narrowed
    assert_empty Sigfactory::ObjectDefiners.shadow_bounds(defs, narrowed)
  end

  def test_rejects_module_class_object_union_nilable_and_untyped_receivers
    text = <<~RUBY
      class Store
        def read = "kept"
      end
      class Note
        def read = "tea"
      end
      store = Store.new
      store.define_singleton_method(:read) { nil }
    RUBY
    texts = { "lib/app.rb" => text }
    defs = Sigfactory::Redefined.definitions(texts)
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil, "Note" => nil },
      modules: Set["Readable"],
      mixins: {}
    )
    lineage = ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { true }) }

    %w[::Module ::Class ::Object ::BasicObject ::Kernel ::Readable ::Store? untyped top bot void self instance class].each do |receiver_type|
      observed = [
        Sigfactory::Parameters::Call.new(
          path: "lib/app.rb", line: 8, name: "define_singleton_method",
          kind: receiver_type == "untyped" ? "untyped" : "typed",
          receiver: "lvar", receiver_type:,
          reached: [], arguments: [["sym", "::Symbol"]],
          keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
        )
      ]
      assert_same defs, Sigfactory::ObjectDefiners.narrow(defs, observed, texts, hierarchy:, lineage_of: lineage),
                  "expected #{receiver_type} to stay open"
    end
  end

  def test_singleton_class_receiver_sets_singleton_nil_and_includes_class_and_module
    text = <<~RUBY
      class Store
        def self.read = "kept"
      end
      class Note
        def self.read = "tea"
      end
      klass = Store
      klass.define_singleton_method(:read) { nil }
    RUBY
    texts = { "lib/app.rb" => text }
    defs = Sigfactory::Redefined.definitions(texts)
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil, "Note" => nil },
      modules: Set.new,
      mixins: {}
    )
    observed = [
      Sigfactory::Parameters::Call.new(
        path: "lib/app.rb", line: 8, name: "define_singleton_method",
        kind: "typed", receiver: "lvar", receiver_type: "singleton(::Store)",
        reached: ["::Kernel#define_singleton_method"], arguments: [["sym", "::Symbol"]],
        keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
      )
    ]
    narrowed = Sigfactory::ObjectDefiners.narrow(
      defs, observed, texts,
      hierarchy:,
      lineage_of: ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { false }) },
      world: Sigfactory::ObjectDefiners.scan_world(texts)
    )
    after = narrowed.find { _1.label == "define_singleton_method" }
    assert_nil after.singleton
    assert_includes after.owners, "Store"
    assert_includes after.owners, "Class"
    assert_includes after.owners, "Module"
    refute_includes after.owners, "Note"
  end

  def test_keeps_open_when_family_constant_is_reassigned_or_subclassed_by_class_new
    text = <<~RUBY
      class Store
        def read = "kept"
      end
      class Note
        def read = "tea"
      end
      Store = Note
      Store.new.define_singleton_method(:read) { nil }
    RUBY
    texts = { "lib/app.rb" => text }
    defs = Sigfactory::Redefined.definitions(texts)
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil, "Note" => nil },
      modules: Set.new,
      mixins: {}
    )
    observed = [
      Sigfactory::Parameters::Call.new(
        path: "lib/app.rb", line: 8, name: "define_singleton_method",
        kind: "typed", receiver: "call", receiver_type: "::Store",
        reached: ["::Kernel#define_singleton_method"], arguments: [["sym", "::Symbol"]],
        keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
      )
    ]
    world = Sigfactory::ObjectDefiners.scan_world(texts)
    assert_includes world.assigned, "Store"
    assert_same defs, Sigfactory::ObjectDefiners.narrow(
      defs, observed, texts,
      hierarchy:,
      lineage_of: ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { false }) },
      world:
    )

    class_new_texts = { "lib/app.rb" => text.sub("Store = Note", "Sub = Class.new(Store)") }
    class_new_world = Sigfactory::ObjectDefiners.scan_world(class_new_texts)
    assert_includes class_new_world.class_new_parents, "Store"
    assert_same defs, Sigfactory::ObjectDefiners.narrow(
      defs, observed, class_new_texts,
      hierarchy:,
      lineage_of: ->(name) { Sigfactory::ObjectDefiners.lineage_of(name, hierarchy, root_class: ->(_) { false }) },
      world: class_new_world
    )
  end

  def test_keeps_open_when_parent_is_incomplete_or_aliased
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Store" => nil },
      modules: Set.new,
      mixins: {}
    )
    assert_nil Sigfactory::ObjectDefiners.lineage_of(
      "Store", hierarchy,
      root_class: ->(_) { false },
      incomplete: ->(name) { name == "Store" }
    )
    assert_equal [], Sigfactory::ObjectDefiners.lineage_of(
      "External", hierarchy,
      root_class: ->(name) { name == "External" },
      incomplete: ->(_) { false }
    )
    assert_nil Sigfactory::ObjectDefiners.lineage_of(
      "External", hierarchy,
      root_class: ->(name) { name == "External" },
      incomplete: ->(name) { name == "External" }
    )
  end

  def test_plain_shadows_falls_back_to_wildcard_selector_and_preserves_generic_singleton
    text = <<~RUBY
      class Box
        def self.read = "box"
      end
      class Store < Box
      end
      class Note
        def read = "tea"
        def label = read
      end
      store = Store.new
      store.define_singleton_method(:read) { nil }
      eval("class Note; def read = 1; end")
    RUBY
    texts = { "lib/app.rb" => text }
    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Box" => nil, "Store" => "Box", "Note" => nil },
      modules: Set.new,
      mixins: {}
    )
    shadows = Sigfactory::PlainShadows.new(texts, hierarchy)
    rows = [
      Sigfactory::Results::Result.new(path: "lib/app.rb", line: 8, owner: "Note", singleton: false, name: "label", body: "::String", body_text: nil, returns: [], input: nil)
    ]
    calls = [
      Sigfactory::Parameters::Call.new(
        path: "lib/app.rb", line: 8, name: "read",
        kind: "typed", receiver: nil, receiver_type: "self",
        reached: ["::Note#read"], arguments: [],
        keywords: {}, spread: nil, placed: nil, gives: "::String", beside: nil
      )
    ]
    narrowed = { "define_singleton_method at lib/app.rb:11" => [["BasicObject", "Box", "Kernel", "Object", "Store"], false] }
    reasons, = shadows.affected(rows, calls, narrowed:)
    assert_includes reasons.keys, ["lib/app.rb", 8]
    assert_match(/eval at lib\/app\.rb:12/, reasons.fetch(["lib/app.rb", 8]))

    generic_text = <<~RUBY
      class Box
        def self.read = "box"
      end
      class Store < Box
      end
      class Caller
        def fetch = Box.read
      end
      Store.define_singleton_method(:read) { nil }
    RUBY
    generic_hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Box" => nil, "Store" => "Box", "Caller" => nil },
      modules: Set.new,
      mixins: {}
    )
    generic_shadows = Sigfactory::PlainShadows.new({ "lib/g.rb" => generic_text }, generic_hierarchy)
    generic_rows = [
      Sigfactory::Results::Result.new(path: "lib/g.rb", line: 7, owner: "Caller", singleton: false, name: "fetch", body: "::String", body_text: nil, returns: [], input: nil)
    ]
    generic_calls = [
      Sigfactory::Parameters::Call.new(
        path: "lib/g.rb", line: 7, name: "read",
        kind: "typed", receiver: "const", receiver_type: "singleton(::Box[::Integer])",
        reached: ["::Box.read"], arguments: [],
        keywords: {}, spread: nil, placed: nil, gives: "::String", beside: nil
      )
    ]
    generic_narrowed = { "define_singleton_method at lib/g.rb:9" => [["BasicObject", "Box", "Class", "Kernel", "Module", "Object", "Store"], nil] }
    generic_reasons, = generic_shadows.affected(generic_rows, generic_calls, narrowed: generic_narrowed)
    assert_includes generic_reasons.keys, ["lib/g.rb", 7]
  end

  def test_keeps_open_on_six_untrusted_receiver_counterexamples
    cases = {
      "instance_exec block rebinds self" => <<~RUBY,
        class Note
          def read = "a"
          def self.one = @one ||= new
        end
        class Store
          def read = "b"
        end
        class Box
          def store = Note.one
          def on(&block) = instance_exec(&block)
        end
        class Shop
          def store = Store.new
          def run = Box.new.on { store.define_singleton_method(:read) { nil } }
        end
      RUBY
      "define_method block rebinds self" => <<~RUBY,
        class Note
          def read = "a"
          def self.one = @one ||= new
        end
        class Store
          def read = "b"
        end
        class Box
          def store = Note.one
          def on(&block)
            self.class.define_method(:go, &block)
            go
          end
        end
        class Shop
          def store = Store.new
          def run = Box.new.on { store.define_singleton_method(:read) { nil } }
        end
      RUBY
      "Store.define_singleton_method(:new) replaced" => <<~RUBY,
        class Note
          def read = "a"
          def self.one = @one ||= new
        end
        class Store
          def read = "b"
        end
        Store.define_singleton_method(:new) { Note.one }
        Store.new.define_singleton_method(:read) { nil }
      RUBY
      "binding.local_variable_set rewrites local" => <<~RUBY,
        class Note
          def read = "a"
          def self.one = @one ||= new
        end
        class Store
          def read = "b"
        end
        class Shop
          def run
            store = Store.new
            binding.local_variable_set(:store, Note.one)
            store.define_singleton_method(:read) { nil }
          end
        end
      RUBY
      "overridden is_a? narrows receiver" => <<~RUBY,
        class Note
          def read = "a"
          def is_a?(klass) = true
        end
        class Store
          def read = "b"
        end
        class Shop
          def run(any)
            any.is_a?(Store) ? any.define_singleton_method(:read) { nil } : nil
          end
        end
      RUBY
      "replaced array element receiver" => <<~RUBY
        class Note
          def read = "a"
          def self.one = @one ||= new
        end
        class Store
          def read = "b"
        end
        class Shop
          def fill(all) = all.replace([Note.one])
          def run
            stores = [Store.new]
            fill(stores)
            stores.each { |s| s.define_singleton_method(:read) { nil } }
          end
        end
      RUBY
    }

    hierarchy = Sigfactory::Receivers.hierarchy(
      parents: { "Note" => nil, "Store" => nil, "Box" => nil, "Shop" => nil },
      modules: Set.new,
      mixins: {}
    )
    cases.each do |name, text|
      texts = { "lib/app.rb" => text }
      defs = Sigfactory::Redefined.definitions(texts)
      target_def = defs.find { _1.label == "define_singleton_method" && _1.names&.include?("read") }
      refute_nil target_def, name
      observed = [
        Sigfactory::Parameters::Call.new(
          path: "lib/app.rb", line: target_def.line, name: "define_singleton_method",
          kind: "typed", receiver: "lvar", receiver_type: "::Store",
          reached: ["::Kernel#define_singleton_method"], arguments: [["sym", "::Symbol"]],
          keywords: {}, spread: nil, placed: nil, gives: "::Symbol", beside: nil
        )
      ]
      world = Sigfactory::ObjectDefiners.scan_world(texts)
      narrowed = Sigfactory::ObjectDefiners.narrow(
        defs, observed, texts,
        hierarchy:,
        lineage_of: ->(n) { Sigfactory::ObjectDefiners.lineage_of(n, hierarchy, root_class: ->(_) { false }) },
        world:,
        replaced: defs
      )
      after = narrowed.find { _1.line == target_def.line && _1.offset == target_def.offset }
      assert_nil after.owners, "expected open for #{name}, got #{after.owners.inspect}"
    end
  end
end
