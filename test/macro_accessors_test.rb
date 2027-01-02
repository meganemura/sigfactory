# frozen_string_literal: true

require "test_helper"

class MacroAccessorsTest < Minitest::Test
  MACRO_SOURCE = <<~RUBY
    class Desk
      def self.keep(*names)
        names.each do |name|
          define_singleton_method(name) { kept[name] }
          define_singleton_method(:"\#{name}=") { |value| kept[name] = value }
        end
      end

      def self.kept = @kept ||= {}
    end
  RUBY

  def macros
    Sigfactory::MacroAccessors.macros({ "library.rb" => MACRO_SOURCE })
  end

  def call(name:, receiver_type:, arg_type:, kind: "typed")
    Sigfactory::Parameters::Call.new(
      path: "lib/app.rb", line: 1, name:, kind:,
      receiver: "const", receiver_type:,
      reached: [], arguments: [["arg", arg_type]],
      keywords: {}, spread: nil, placed: nil, gives: arg_type, beside: nil
    )
  end

  def test_discovers_macro_without_hardcoded_names
    found = macros
    assert_equal 1, found.size
    assert_equal "Desk", found.first.owner
    assert_equal "keep", found.first.macro
    assert_equal "kept", found.first.store
  end

  def test_rejects_reopened_macro_class_in_library
    assert_empty Sigfactory::MacroAccessors.macros({ "a.rb" => MACRO_SOURCE, "b.rb" => "def Desk.kept = {}\n" })
  end

  def test_infers_union_and_rejects_counterexamples
    good = <<~RUBY
      class Now < Desk
        keep :clerk
      end
      class Clerk; end
      class Door
        def open = Now.clerk = Clerk.new
      end
      class Shop
        def clerk = Now.clerk
      end
    RUBY
    texts = { "lib/app.rb" => good }
    accessors = Sigfactory::MacroAccessors.declared(texts, macros)
    assert_equal 1, accessors.size

    sig = Sigfactory::MacroAccessors.signatures(
      accessors,
      [call(name: "clerk=", receiver_type: "singleton(::Now)", arg_type: "::Clerk")],
      texts
    )
    assert_includes sig, "def self.clerk: () -> (::Clerk | nil)"

    # Multiple write types widen to a union.
    two = { "lib/app.rb" => "#{good}class NightDoor\n  def open = Now.clerk = \"Ann\"\nend\n" }
    two_sig = Sigfactory::MacroAccessors.signatures(
      Sigfactory::MacroAccessors.declared(two, macros),
      [
        call(name: "clerk=", receiver_type: "singleton(::Now)", arg_type: "::Clerk"),
        call(name: "clerk=", receiver_type: "singleton(::Now)", arg_type: "::String")
      ],
      two
    )
    assert_includes two_sig, "def self.clerk: () -> (::Clerk | ::String | nil)"

    # Nested self / instance / CurrentAttributes mark are refused.
    %w[::Array[self] ::Array[instance] ::Sigfactory::_CurrentHeld_1 untyped top void T].each do |bad_type|
      bad_sig = Sigfactory::MacroAccessors.signatures(
        accessors,
        [call(name: "clerk=", receiver_type: "singleton(::Now)", arg_type: bad_type)],
        texts
      )
      assert_includes bad_sig, "def self.clerk: () -> untyped", bad_type
    end

    # Zero writes gives bare `nil`, not `(nil)`.
    zero_text = { "lib/app.rb" => "class Now < Desk\n  keep :clerk\nend\n" }
    zero_sig = Sigfactory::MacroAccessors.signatures(Sigfactory::MacroAccessors.declared(zero_text, macros), [], zero_text)
    assert_includes zero_sig, "def self.clerk: () -> nil"

    # Rejects counterexamples: public_send to writer, store, macro, multi-assign,
    # singleton_class, @kept direct access, nested shadowing, reserved name.
    ["#{good}Now.public_send(:clerk=, \"Ann\")\n",
     "#{good}Now.public_send(:kept)[:clerk] = \"Ann\"\n",
     "#{good}Now.public_send(:keep, :other)\n",
     "#{good}Now.clerk, x = \"Ann\", 1\n",
     "#{good}Now.singleton_class.attr_accessor :clerk\n",
     "#{good}class Class\n  def smash\n    @kept[:clerk] = \"Ann\"\n  end\nend\n",
     "#{good}module M\n  class Desk; end\nend\n",
     "class Now < Desk\n  keep :kept\nend\n",
     "class Now < Desk\n  keep :new\nend\n"].each do |bad|
      assert_empty Sigfactory::MacroAccessors.declared({ "lib/app.rb" => bad }, macros), bad
    end
  end
end
