# frozen_string_literal: true

require "test_helper"

class GuardChainsTest < Minitest::Test
  RUNNER_SOURCE = <<~RUBY
    class BaseRunner
      def self.hooks = @hooks ||= []
      def self.before_step(hook) = hooks << hook
      def run_action(action)
        self.class.hooks.each do |hook|
          send(hook)
          return if @aborted
        end
        send(action)
      end
      def abort_run = @aborted = true
    end
  RUBY

  def runners
    Sigfactory::GuardChains.runners({ "library.rb" => RUNNER_SOURCE })
  end

  def narrow(texts, body: "::Clerk | nil", owner: "Shop", action: "seller")
    rows = [
      Sigfactory::Results::Result.new(
        path: "lib/app.rb", line: 1, owner:, singleton: false, name: action,
        body:, body_text: nil, returns: [], input: nil
      )
    ]
    out = Sigfactory::GuardChains.narrow(rows, texts, runners)
    out.first.body
  end

  def test_discovers_runner_without_hardcoded_names
    found = runners
    assert_equal 1, found.size
    runner = found.first
    assert_equal "BaseRunner", runner.owner
    assert_equal "before_step", runner.register
    assert_equal "hooks", runner.list
    assert_equal "abort_run", runner.halt
    assert_equal "run_action", runner.run
  end

  def test_rejects_runner_with_conflicting_singleton_and_instance_methods
    bad = RUNNER_SOURCE.sub("end\n", "  def hooks = @aborted = false\nend\n")
    assert_empty Sigfactory::GuardChains.runners({ "library.rb" => bad })
  end

  def test_rejects_reopened_runner_across_library_files
    assert_empty Sigfactory::GuardChains.runners({ "a.rb" => RUNNER_SOURCE, "b.rb" => "class BaseRunner; end\n" })
  end

  def test_narrows_guarded_action_and_keeps_counterexamples_nilable
    good = <<~RUBY
      class Now
        def self.clerk = @clerk
        def self.clerk=(clerk)
          @clerk = clerk
        end
      end
      class Clerk; end
      class Shop < BaseRunner
        before_step :sign_in
        def initialize(name) = @name = name
        def sign_in
          if @name.empty?
            abort_run
          else
            Now.clerk = Clerk.new
          end
        end
        def seller = Now.clerk
      end
      Shop.new("").run_action(:seller)
    RUBY
    assert_equal "::Clerk", narrow({ "lib/app.rb" => good })

    # Counterexample 1: missing halt branch.
    missing_halt = good.sub("if @name.empty?\n      abort_run\n    else\n      Now.clerk = Clerk.new\n    end", "Now.clerk = Clerk.new unless @name.empty?")
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => missing_halt })

    # Counterexample 2: direct call outside runner.
    direct_call = "#{good}Shop.new(\"\").seller\n"
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => direct_call })

    # Return in step does not halt runner (skipping step_2).
    return_skip = <<~RUBY
      class Now
        def self.clerk = @clerk
        def self.clerk=(clerk) = @clerk = clerk
      end
      class Clerk; end
      class Shop < BaseRunner
        before_step :step_1
        before_step :step_2
        def step_1
          Now.clerk = Clerk.new
          return
        end
        def step_2
          Now.clerk = nil
        end
        def seller = Now.clerk
      end
    RUBY
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => return_skip })

    # Early return before setting slot.
    early_return = good.sub("if @name.empty?\n      abort_run\n    else\n      Now.clerk = Clerk.new\n    end", "return if @name.empty?\n    Now.clerk = Clerk.new")
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => early_return })

    # Code after abort_run clearing @aborted.
    post_halt = good.sub("abort_run", "abort_run\n      @aborted = false")
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => post_halt })

    # Writer in another file at overlapping byte offsets.
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => good, "lib/other.rb" => "Now.clerk = nil\n" })

    # Pattern matching `in` arm resetting slot.
    in_arm = <<~RUBY
      class Now
        def self.clerk = @clerk
        def self.clerk=(clerk) = @clerk = clerk
      end
      class Clerk; end
      class Shop < BaseRunner
        before_step :step_1
        before_step :step_2
        def step_1 = Now.clerk = Clerk.new
        def step_2
          case @x
          in Integer then Now.clerk = nil
          else Now.clerk = Clerk.new
          end
        end
        def seller = Now.clerk
      end
    RUBY
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => in_arm })

    # Writer inside predicate or call argument.
    pred_write = good.sub("if @name.empty?", "if (Now.clerk = nil; @name.empty?)")
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => pred_write })

    # External mutation of hooks list.
    cleared_hooks = "#{good}Shop.hooks.clear\n"
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => cleared_hooks })

    # Thread.new / Fiber.new / def Now.clerk / &:seller / constant reassignment.
    ["#{good}Thread.new { Now.clerk = nil }\n",
     "#{good}Fiber.new { }\n",
     "#{good}def Now.clerk = nil\n",
     "#{good}[Shop.new(\"\")].map(&:seller)\n",
     "#{good}Clerk = NilClass\n",
     "#{good}class BaseRunner; def abort_run = nil; end\n",
     "#{good}Now.extend(OtherMod)\n"].each do |bad|
      assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => bad }), bad
    end

    # Slot write via helper method on another instance.
    helper_write = <<~RUBY
      class Now
        def self.clerk = @clerk
        def self.clerk=(clerk) = @clerk = clerk
      end
      class Clerk; end
      class Shop < BaseRunner
        before_step :step_1
        before_step :step_2
        def initialize(bad = false) = @bad = bad
        def step_1
          Now.clerk = Clerk.new
          Shop.new(true).step_2 unless @bad
        end
        def step_2
          if @bad
            Now.clerk = nil
            abort_run
          end
        end
        def seller = Now.clerk
      end
    RUBY
    assert_equal "::Clerk | nil", narrow({ "lib/app.rb" => helper_write })
  end
end
