# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/delegation_macros"

class DelegationMacrosTest < Minitest::Test
  DEFINE_METHOD_LIB = <<~'RUBY'
    class Module
      def pass(*names, to:)
        names.each do |name|
          define_method(name) { |*list, **options, &block| __send__(to).__send__(name, *list, **options, &block) }
        end
      end
    end
  RUBY

  MODULE_EVAL_LIB = <<~'RUBY'
    class Module
      def pass(*names, to:)
        code = names.map { |name| "def #{name}(...) = #{to}.#{name}(...)" }
        module_eval(code.join("\n"))
      end
    end
  RUBY

  def test_extracts_forwarding_macros_without_hardcoding_name
    assert_equal ["pass"], Sigfactory::DelegationMacros.macros("library.rb" => DEFINE_METHOD_LIB)
    assert_equal ["pass"], Sigfactory::DelegationMacros.macros("library.rb" => MODULE_EVAL_LIB)

    renamed = DEFINE_METHOD_LIB.sub("def pass", "def forward_to")
    assert_equal ["forward_to"], Sigfactory::DelegationMacros.macros("library.rb" => renamed)
  end

  def test_rejects_altered_or_impure_macros
    extra_stmt = <<~'RUBY'
      class Module
        def pass(*names, to:)
          log(names)
          names.each do |name|
            define_method(name) { |*list, **options, &block| __send__(to).__send__(name, *list, **options, &block) }
          end
        end
      end
    RUBY
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => extra_stmt)

    wrong_target = <<~'RUBY'
      class Module
        def pass(*names, to:)
          names.each do |name|
            define_method(name) { |*list, **options, &block| __send__(to).__send__(:first, *list, **options, &block) }
          end
        end
      end
    RUBY
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => wrong_target)

    mutated = DEFINE_METHOD_LIB + "\nclass Module\n  def define_method(*) = nil\nend\n"
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => mutated)

    array_map = "class Array\n  def map = ['def foo(...) = 42']\nend\n" + MODULE_EVAL_LIB
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => array_map)

    cond_redef = <<~'RUBY'
      class Module
        def pass(*names, to:)
          names.each do |name|
            define_method(name) { |*list, **options, &block| __send__(to).__send__(name, *list, **options, &block) }
          end
        end
        if true
          def pass(*names, to:) = nil
        end
      end
    RUBY
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => cond_redef)

    shadowed_param = <<~'RUBY'
      class Module
        def pass(*names, to:)
          names.each do |to|
            define_method(to) { |*list, **options, &block| __send__(to).__send__(to, *list, **options, &block) }
          end
        end
      end
    RUBY
    assert_equal [], Sigfactory::DelegationMacros.macros("library.rb" => shadowed_param)
  end

  def test_collects_calls_and_rejects_altered_app_code
    app = <<~RUBY
      class Label
        private
        attr_reader :sheet
        pass :line, to: :sheet
      end
    RUBY
    calls = Sigfactory::DelegationMacros.calls({ "lib/label.rb" => app }, ["pass"])
    assert_equal 1, calls.size
    assert_equal "Label", calls.first.owner
    assert_equal "line", calls.first.name
    assert_equal "sheet", calls.first.to

    altered = app + "\nclass Module\n  def pass(*) = nil\nend\n"
    assert_equal [], Sigfactory::DelegationMacros.calls({ "lib/label.rb" => altered }, ["pass"])

    aliased = app + "\nclass Label\n  alias_method :old_pass, :pass\n  alias_method :pass, :other\nend\n"
    assert_equal [], Sigfactory::DelegationMacros.calls({ "lib/label.rb" => aliased }, ["pass"])

    dyn_def = app + "\nm = :pass\nModule.define_method(m) { |*a, to:| }\n"
    assert_equal [], Sigfactory::DelegationMacros.calls({ "lib/label.rb" => dyn_def }, ["pass"])

    eval_app = app + "\nModule.module_eval('def pass(*a, to:); end')\n"
    assert_equal [], Sigfactory::DelegationMacros.calls({ "lib/label.rb" => eval_app }, ["pass"])
  end

  def test_delegated_rejects_subclass_override
    decision = Sigfactory::Results::Decision.new(owner: "::Label", name: "line", singleton: false, type: nil, reason: "untyped", pure: false)
    delegation = Sigfactory::Results::Delegation.new(owner: "::Label", name: "line", method: "line", to: "sheet", allow_nil: false)
    decisions = {
      ["::Label", "sheet", false] => Sigfactory::Results::Decision.new(owner: "::Label", name: "sheet", singleton: false, type: "::Receipt", reason: nil, pure: true),
      ["::Receipt", "line", false] => Sigfactory::Results::Decision.new(owner: "::Receipt", name: "line", singleton: false, type: "::String", reason: nil, pure: true)
    }

    ok = Sigfactory::Results.delegated(decision, delegation, decisions, {}, Set.new, {}, overridden_below: ->(_k, _m) { false })
    assert_equal "::String", ok.type

    overridden = Sigfactory::Results.delegated(decision, delegation, decisions, {}, Set.new, {}, overridden_below: ->(k, m) { k == "::Receipt" && m == "line" })
    assert_nil overridden.type
    assert_match(/subclass of ::Receipt overrides line/, overridden.reason.to_s)
  end
end
