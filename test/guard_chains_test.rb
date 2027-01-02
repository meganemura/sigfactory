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
        def self.clerk=(clerk)
          @clerk = clerk
        end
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
        def self.clerk=(clerk)
          @clerk = clerk
        end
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
        def self.clerk=(clerk)
          @clerk = clerk
        end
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

  def test_narrow_with_notes_and_implements_typed_lines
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
    RUBY
    rows = [
      Sigfactory::Results::Result.new(
        path: "lib/app.rb", line: 18, owner: "::Shop", singleton: false, name: "seller",
        body: "::Clerk | nil", body_text: nil, returns: [], input: nil
      )
    ]
    next_rows, notes = Sigfactory::GuardChains.narrow_with_notes(rows, { "lib/app.rb" => good }, runners)
    assert_equal "::Clerk", next_rows.first.body
    assert_equal({ "lib/app.rb" => { 18 => "::Clerk" } }, notes)

    annotated = Sigfactory::Implements.typed_lines(good, notes.fetch("lib/app.rb"))
    assert_includes annotated, "  def seller = Now.clerk #: ::Clerk\n"
    assert_equal good.lines.size, annotated.lines.size
  end

  def test_guarded_controller_actions_for_rails_before_action_and_current_attributes
    source = <<~RUBY
      class User; end
      class Current
        def self.user = @user
        def self.user=(u)
          @user = u
        end
      end
      class BooksController
        def require_authentication
          resume_session
        end

        def resume_session
          if @token.nil?
            redirect_to "/login"
          else
            Current.user = User.new
          end
        end

        def reset_user
          Current.user = nil
        end

        def viewer = Current.user
        def public_viewer = Current.user
      end
    RUBY
    files = { "app/controllers/books_controller.rb" => source }
    place = ->(line) { Sigfactory::Facts::Place.new(path: "app/controllers/books_controller.rb", line:) }
    defined = {
      "require_authentication" => place.(9),
      "resume_session" => place.(13),
      "reset_user" => place.(21),
      "viewer" => place.(25),
      "public_viewer" => place.(26)
    }
    cb_auth = Sigfactory::Facts::ActionCallback.new(method: "require_authentication", only: ["viewer"], except: [], conditional: false)
    ctrl = Sigfactory::Facts::Controller.new(
      name: "BooksController", actions: %w[viewer public_viewer], callbacks: [cb_auth], defined:
    )
    readers = [["::Current", "user", "::User | nil"]]

    narrowed, notes = Sigfactory::GuardChains.guarded_controller_actions(files, [ctrl], readers)
    assert_equal({ ["BooksController", "viewer"] => "::User" }, narrowed)
    assert_equal({ "app/controllers/books_controller.rb" => { 25 => "::User" } }, notes)

    # Conditional before_action is rejected.
    cb_cond = cb_auth.with(conditional: true)
    assert_empty Sigfactory::GuardChains.guarded_controller_actions(files, [ctrl.with(callbacks: [cb_cond])], readers).first

    # around_action is rejected.
    assert_empty Sigfactory::GuardChains.guarded_controller_actions(files, [ctrl.with(arounds: [cb_auth])], readers).first

    # Subsequent before_action resetting Current.user breaks the guard.
    cb_reset = Sigfactory::Facts::ActionCallback.new(method: "reset_user", only: nil, except: [], conditional: false)
    assert_empty Sigfactory::GuardChains.guarded_controller_actions(files, [ctrl.with(callbacks: [cb_auth, cb_reset])], readers).first

    # Direct Current.reset inside action body before @user = Current.user breaks narrowing.
    action_reset = source.sub("def viewer = Current.user", "def viewer\n    Current.reset\n    @user = Current.user\n  end")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => action_reset }, [ctrl], readers).last

    # Direct Current.reset inside callback expression (if/local assign) breaks guard.
    cb_expr_reset = source.sub("Current.user = User.new", "Current.user = User.new\n      x = Current.reset")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => cb_expr_reset }, [ctrl], readers).first

    # Constant alias `C = Current` breaks narrowing.
    aliased = "#{source}\nC = Current\n"
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => aliased }, [ctrl], readers).first

    # `define_method` defining a mutating helper breaks guard.
    dyn_def = source.sub("def reset_user", "define_method(:wipe) { Current.reset }\n  def reset_user").sub("Current.user = User.new", "Current.user = User.new\n      wipe")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => dyn_def }, [ctrl], readers).first

    # Default parameter calling Current.reset breaks guard.
    def_param = source.sub("def reset_user", "def helper(x = Current.reset) = x\n  def reset_user").sub("Current.user = User.new", "Current.user = User.new\n      helper")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => def_param }, [ctrl], readers).first

    # `alias_method` exposing the guarded action breaks guard.
    aliased_action = source.sub("def viewer = Current.user", "def viewer = Current.user\n  alias_method :bypass_viewer, :viewer")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => aliased_action }, [ctrl], readers).first

    # Multibyte characters before assignment with trailing `; Current.reset` must not be narrowed.
    utf8_trail = source.sub("def viewer = Current.user", "def viewer\n    あ = Current.user; Current.reset\n  end")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => utf8_trail }, [ctrl], readers).last

    # `class << self; def new` must disqualify guaranteed_non_nil?.
    evil_new = source.sub("class User; end", "class User\n  class << self\n    def new = nil\n  end\nend")
    assert_empty Sigfactory::GuardChains.guarded_controller_actions({ "app/controllers/books_controller.rb" => evil_new }, [ctrl], readers).first
  end

  def test_discovers_until_loop_runner_and_forbids_overriding_predicate
    until_runner = <<~RUBY
      class LoopRunner
        class << self
          def steps
            @steps = [] unless @steps
            @steps
          end

          def before(step)
            steps.push(step)
          end
        end

        def run(action)
          chain = [*self.class.steps, action]
          public_send(chain.shift) until chain.empty? || stopped?
        end

        def stop
          @state = :stopped
        end

        private

        def stopped?
          @state == :stopped
        end
      end
    RUBY
    found = Sigfactory::GuardChains.runners({ "library_2.rb" => until_runner })
    assert_equal 1, found.size
    assert_equal "stopped?", found.first.pred

    good = <<~RUBY
      class Now
        def self.clerk = @clerk
        def self.clerk=(clerk)
          @clerk = clerk
        end
      end
      class Clerk; end
      class Shop < LoopRunner
        before :sign_in
        def initialize(name) = @name = name
        def sign_in
          if @name.empty?
            stop
          else
            Now.clerk = Clerk.new
          end
        end
        def seller = Now.clerk
      end
    RUBY
    rows = [
      Sigfactory::Results::Result.new(
        path: "lib/app.rb", line: 18, owner: "::Shop", singleton: false, name: "seller",
        body: "::Clerk | nil", body_text: nil, returns: [], input: nil
      )
    ]
    assert_equal "::Clerk", Sigfactory::GuardChains.narrow(rows, { "lib/app.rb" => good }, found).first.body

    # Overriding the halt predicate must keep the action nilable.
    bad_pred = good.sub("def seller = Now.clerk", "def stopped? = false\n  def seller = Now.clerk")
    assert_equal "::Clerk | nil", Sigfactory::GuardChains.narrow(rows, { "lib/app.rb" => bad_pred }, found).first.body
  end
end
