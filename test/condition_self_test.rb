# frozen_string_literal: true

require "test_helper"

# The conditions that a controller hands to a macro: the rule on texts alone,
# and the check of a booted shop.
class ConditionSelfTest < Minitest::Test
  # Each refused call is written as «name».
  def condition(text)
    plain = text.delete("«»")
    rows = text.to_enum(:scan, /«(\w+)»/).map do
      before = Regexp.last_match.pre_match.delete("«»")
      Sigfactory::Diagnostic.new(path: "a.rb", line: before.count("\n") + 1, column: before.lines.last.to_s.delete_suffix("\n").size, severity: "error", id: "Ruby::NoMethod",
                                 message: "Type `singleton(::Pages)` does not have method `#{Regexp.last_match(1)}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
    [Sigfactory::ConditionSelf.new(plain, rows), rows]
  end

  def test_the_condition_runs_on_a_controller
    assert_equal "class Pages\n  keeps :a, if: -> {::Pages.new.instance_exec{ params[:a] }}\nend\n", condition("class Pages\n  keeps :a, if: -> { «params»[:a] }\nend\n").first.written
    assert_equal "class Pages\n  def self.keeps(*) = super(*, unless: proc do::Pages.new.instance_exec{ params }end)\nend\n",
                 condition("class Pages\n  def self.keeps(*) = super(*, unless: proc do «params» end)\nend\n").first.written
  end

  def test_rails_runs_the_lambda_of_a_layout_and_of_a_rescue_on_the_controller
    assert_equal "layout -> {::Pages.new.instance_exec{ request.xhr? }}\n", condition("layout -> { «request».xhr? }\n").first.written
    assert_equal "rescue_from KeyError, with: ->(error) {::Pages.new.instance_exec{ head(error) }}\n", condition("rescue_from KeyError, with: ->(error) { «head»(error) }\n").first.written
    assert_nil condition("rescue_from KeyError, with: proc { |error| «head»(error) }\n").first.written
  end

  def test_a_method_that_a_concern_defines_runs_on_a_class_that_holds_it
    row = ->(text, name) do
      line = text.lines.index { _1.include?(name) }
      Sigfactory::Diagnostic.new(path: "a.rb", line: line + 1, column: text.lines[line].index(name), severity: "error", id: "Ruby::NoMethod",
                                 message: "Type `self` does not have method `#{name}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
    written = ->(text, name) { Sigfactory::ConditionSelf.new(text, [row.(text, name)], extended: { "Tagged::ClassMethods" => "::Page" }).written }
    text = "module Tagged\n  class_methods do\n    def tag(name)\n      define_method(name) { |one| tags[one] }\n    end\n  end\nend\n"
    assert_equal text.sub("| tags[one] }", "|::Page.new.instance_exec{ tags[one] }}"), written.(text, "tags")
    plain = text.sub("|one| ", "").sub("[one]", "")
    assert_equal plain.sub("{ tags }", "{::Page.new.instance_exec{ tags }}"), written.(plain, "tags")
    assert_equal plain.sub("{ tags }", "{::Page.new.instance_exec{ tags }}").sub("class_methods do", "module ClassMethods"), written.(plain.sub("class_methods do", "module ClassMethods"), "tags")
    assert_nil written.(plain.sub("class_methods do", "included do"), "tags")
    assert_nil written.(plain.sub("Tagged", "Other"), "tags")
    assert_nil written.(plain.sub("define_method(name)", "later(name)"), "tags")
  end

  def test_a_load_hook_runs_its_block_on_the_class_that_loads
    written = ->(text) do
      column = text.index("prepend")
      row = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column:, severity: "error", id: "Ruby::NoMethod",
                                       message: "Type `::Object` does not have method `prepend`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      Sigfactory::ConditionSelf.new(text, [row], loaded: { "active_record" => "::ActiveRecord::Base" }).written
    end
    assert_equal "ActiveSupport.on_load(:active_record) {::ActiveRecord::Base.instance_exec{ prepend Audited }}\n", written.("ActiveSupport.on_load(:active_record) { prepend Audited }\n")
    ["ActiveSupport.on_load(:active_job) { prepend Audited }\n", "ActiveSupport.on_load(:active_record, yield: true) { prepend Audited }\n",
     "ActiveSupport.on_load(:active_record) { |base| prepend Audited }\n", "Later.on_load(:active_record) { prepend Audited }\n", "prepend Audited\n",
     "ActiveSupport.on_load(:active_record) { 1 }; prepend Audited\n"].each { |text| assert_nil written.(text), text }
  end

  def test_a_mailer_runs_the_lambdas_of_its_defaults
    assert_equal "default from: -> {::Pages.new.instance_exec{ sender }}, to: \"a@b.c\"\n", condition("default from: -> { «sender» }, to: \"a@b.c\"\n").first.written
    assert_equal "default from: ->(mail) {::Pages.new.instance_exec{ sender }}\n", condition("default from: ->(mail) { «sender» }\n").first.written
  end

  # The value of another key, a lambda with a parameter, a call outside the
  # lambda, and a method of the controller itself run elsewhere or on nobody
  # knows what.
  def test_what_is_no_condition_is_read_as_it_is
    ["keeps :a, with: -> { «params» }\n", "keeps :a, if: ->(one) { «params» }\n", "keeps «params», if: -> { 1 }\n", "keeps :a, if: «params»\n",
     "other.keeps :a, if: -> { «params» }\n", "def index = keeps(:a, if: -> { «params» })\n"].each { |text| assert_nil condition(text).first.written, text }
  end

  def test_a_condition_with_a_refusal_left_keeps_all_of_them
    one, rows = condition("keeps :a, if: -> { «params» && «parms» }\nkeeps :b, if: -> { «params» }\n")
    assert_equal [rows.last], one.gone([rows[1]])
    assert_equal rows, one.gone([])
  end

  def test_the_check_reads_a_condition_on_the_controller
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/pages_controller.rb"), <<~RUBY)
        class PagesController < ActionController::Base
          def self.keeps(*actions, **options)
            after_action(only: actions, **options) { nil }
          end

          keeps :index, if: -> { params[:page].blank? }
          keeps :index, if: -> { parms[:page].blank? }
          keeps :index, unless: proc { request.get? && shown? }
          def self.later = keeps(params)
          layout -> { request.xhr? ? false : "application" }
          layout -> { requst.xhr? ? false : "application" }
          rescue_from(KeyError, with: ->(error) { redirect_to("/", alert: error.message) })
          rescue_from(KeyError, with: ->(error) { redirect_two("/", alert: error.message) })

          def index = head(:ok)

          private

          def shown? = true
        end
      RUBY
      File.write(File.join(dir, "app/mailers/notes_mailer.rb"), <<~RUBY)
        class NotesMailer < ActionMailer::Base
          default from: -> { sender }, to: "to@example.com"
          default reply_to: -> { sendr }

          def note = mail

          private

          def sender = "from@example.com"
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[3], out.lines.filter_map { _1[/notes_mailer\.rb:(\d+):/, 1] }, out + err
      assert_equal %w[7 9 11 13], out.lines.filter_map { _1[/pages_controller\.rb:(\d+):/, 1] }, out + err
    end
  end
end
