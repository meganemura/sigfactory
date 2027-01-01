# frozen_string_literal: true

require "test_helper"

# The conditions that a controller hands to a macro: the rule on texts alone,
# and the check of a booted shop.
class ConditionSelfTest < Minitest::Test
  def on(owner) = Sigfactory::ConditionSelf.object(owner)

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
    assert_equal "class Pages\n  keeps :a, if: -> { #{on("::Pages")}.instance_exec do  params[:a]  end }\nend\n", condition("class Pages\n  keeps :a, if: -> { «params»[:a] }\nend\n").first.written
    assert_equal "class Pages\n  def self.keeps(*) = super(*, unless: proc do #{on("::Pages")}.instance_exec do  params  end end)\nend\n",
                 condition("class Pages\n  def self.keeps(*) = super(*, unless: proc do «params» end)\nend\n").first.written
  end

  def test_rails_runs_the_lambda_of_a_layout_and_of_a_rescue_on_the_controller
    assert_equal "layout -> { #{on("::Pages")}.instance_exec do  request.xhr?  end }\n", condition("layout -> { «request».xhr? }\n").first.written
    assert_equal "rescue_from KeyError, with: ->(error) { #{on("::Pages")}.instance_exec do  head(error)  end }\n", condition("rescue_from KeyError, with: ->(error) { «head»(error) }\n").first.written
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
    assert_equal text.sub("| tags[one] }", "| #{on("::Page")}.instance_exec do  tags[one]  end }"), written.(text, "tags")
    plain = text.sub("|one| ", "").sub("[one]", "")
    assert_equal plain.sub("{ tags }", "{ #{on("::Page")}.instance_exec do  tags  end }"), written.(plain, "tags")
    assert_equal plain.sub("{ tags }", "{ #{on("::Page")}.instance_exec do  tags  end }").sub("class_methods do", "module ClassMethods"), written.(plain.sub("class_methods do", "module ClassMethods"), "tags")
    assert_nil written.(plain.sub("class_methods do", "included do"), "tags")
    assert_nil written.(plain.sub("Tagged", "Other"), "tags")
    assert_nil written.(plain.sub("define_method(name)", "later(name)"), "tags")
  end

  def test_a_method_made_for_each_of_a_list_runs_on_an_object_of_the_class
    rows = ->(text) do
      text.lines.each_with_index.filter_map do |line, at|
        column = line.index("label") or next
        Sigfactory::Diagnostic.new(path: "a.rb", line: at + 1, column:, severity: "error", id: "Ruby::NoMethod", message: "Type `self` does not have method `label`",
                                   model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      end
    end
    made = ->(text) { Sigfactory::ConditionSelf.new(text, rows.(text)) }
    text = "module Shop\n  class Tag\n    %w[a b].each do |name|\n      define_method(name) { label.upcase }\n    end\n  end\nend\n"
    written = text.sub("{ label.upcase }", "{ #{on("::Shop::Tag")}.instance_exec do  label.upcase  end }")
    assert_equal written, made.(text).written
    ["KINDS", "{ a: 1 }"].each { |list| assert_equal written.sub("%w[a b]", list), made.(text.sub("%w[a b]", list)).written }
    assert_equal written.sub("class Tag", "class ::Tag").sub("::Shop::Tag", "::Tag"), made.(text.sub("class Tag", "class ::Tag")).written
    ["Kinds", "kinds", "other.kinds"].each { |list| assert_nil made.(text.sub("%w[a b]", list)).written, list }
    ["module Tag", "class << self"].each { |head| assert_nil made.(text.sub("class Tag", head)).written, head }
    assert_nil made.(text.sub(".each do", ".each_other do")).written
    assert_nil made.(text.sub("define_method(name)", "other.define_method(name)")).written

    rescued = text.sub("{ label.upcase }", "do\n        label.upcase\n      rescue ArgumentError\n        nil\n      end")
    assert_includes made.(rescued).written, "rescue ArgumentError"

    one = made.(text)
    refused = rows.(text)
    assert_equal refused, one.gone([])
    assert_empty one.gone([refused.first.with(message: "Type `::String` does not have method `upcase`")]), "a misspelled call behind it"
    assert_equal refused, one.gone([refused.first.with(message: "Type `::String` does not have method `upcase`")], [refused.first.with(message: "Type `::String` does not have method `upcase`")])
    assert_empty one.gone([refused.first.with(message: "Type `(::String | nil)` does not have method `upcase`")]), "no later pass sees the nil behind the call"
    assert_empty one.gone([refused.first.with(id: "Ruby::ArgumentTypeMismatch", message: "Cannot pass a value of type `::String` as an argument of type `::int`")])
  end

  def test_the_check_reads_a_method_made_for_each_of_a_list
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/models/tag.rb"), <<~RUBY)
        class Tag
          def initialize(name) = @name = name
          def label = "a"
          %w[red blue].each do |color|
            define_method(color) { label.upcase }
            define_method("\#{color}_two") { label.upcse }
            define_method("\#{color}_three") { lable }
          end
        end
      RUBY
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[6 7], out.lines.filter_map { _1[/models\/tag\.rb:(\d+):/, 1] }, out + err
    end
  end

  def test_a_load_hook_runs_its_block_on_the_class_that_loads
    written = ->(text) do
      column = text.index("prepend")
      row = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column:, severity: "error", id: "Ruby::NoMethod",
                                       message: "Type `::Object` does not have method `prepend`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      Sigfactory::ConditionSelf.new(text, [row], loaded: { "active_record" => "::ActiveRecord::Base" }).written
    end
    assert_equal "ActiveSupport.on_load(:active_record) { ::ActiveRecord::Base.instance_exec do  prepend Audited  end }\n", written.("ActiveSupport.on_load(:active_record) { prepend Audited }\n")
    ["ActiveSupport.on_load(:active_job) { prepend Audited }\n", "ActiveSupport.on_load(:active_record, yield: true) { prepend Audited }\n",
     "ActiveSupport.on_load(:active_record) { |base| prepend Audited }\n", "Later.on_load(:active_record) { prepend Audited }\n", "prepend Audited\n",
     "ActiveSupport.on_load(:active_record) { 1 }; prepend Audited\n"].each { |text| assert_nil written.(text), text }
  end

  def test_a_mailer_runs_the_lambdas_of_its_defaults
    assert_equal "default from: -> { #{on("::Pages")}.instance_exec do  sender  end }, to: \"a@b.c\"\n", condition("default from: -> { «sender» }, to: \"a@b.c\"\n").first.written
    assert_equal "default from: ->(mail) { #{on("::Pages")}.instance_exec do  sender  end }\n", condition("default from: ->(mail) { «sender» }\n").first.written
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

  def test_the_block_of_configure_runs_on_the_application
    written = ->(text, loaded: { Sigfactory::ConditionSelf::CONFIGURE => "::Rails.application" }) do
      row = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: text.index("config."), severity: "error", id: "Ruby::NoMethod",
                                       message: "Type `::Object` does not have method `config`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
      Sigfactory::ConditionSelf.new(text, [row], loaded:).written
    end
    assert_equal "Rails.application.configure { ::Rails.application.instance_exec do  config.hosts.clear  end }\n", written.("Rails.application.configure { config.hosts.clear }\n")
    ["Later.configure { config.hosts.clear }\n", "Rails.application.configure { |app| config.hosts.clear }\n", "Rails.application.configure(1) { config.hosts.clear }\n",
     "def a = Rails.application.configure { config.hosts.clear }\n", "Rails.application.configure { 1 }; config.hosts.clear\n"].each { |text| assert_nil written.(text), text }
    assert_nil written.("Rails.application.configure { config.hosts.clear }\n", loaded: {}), "the app has a configure of its own"
  end

  # A hook in the block runs on its own base.
  def test_a_load_hook_in_a_block_of_configure
    text = "Rails.application.configure do\n  config.hosts.clear\n  ActiveSupport.on_load(:active_record) { include Audited }\nend\n"
    row = ->(name) do
      line = text.lines.index { _1.match?(/\b#{name}\b/) }
      Sigfactory::Diagnostic.new(path: "a.rb", line: line + 1, column: text.lines[line].index(name), severity: "error", id: "Ruby::NoMethod",
                                 message: "Type `::Object` does not have method `#{name}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    end
    loaded = { Sigfactory::ConditionSelf::CONFIGURE => "::Rails.application", "active_record" => "::ActiveRecord::Base" }
    hook = text.sub("{ include Audited }", "{ ::ActiveRecord::Base.instance_exec do  include Audited  end }")
    assert_equal hook, Sigfactory::ConditionSelf.new(text, [row.("include")], loaded:).written
    both = Sigfactory::ConditionSelf.new(text, [row.("include"), row.("config")], loaded:)
    assert_equal hook.sub("configure do\n", "configure do ::Rails.application.instance_exec do \n").sub(/end\n\z/, " end end\n"), both.written
    assert_equal 2, both.gone([]).size
  end

  def test_the_check_reads_a_block_of_configure
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_db = true\n", mode: "a")
      File.write(File.join(dir, "db/seeds.rb"), "Rails.application.configure do\n  config.active_job.queue_adapter = :async\nend\nRails.application.configure do\n  confgi.active_job.queue_adapter = :async\nend\nconfig.hosts\nRails.application.configure do\n  config.hosts\n  ActiveSupport.on_load(:active_record) { include Comparable }\nend\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 7], out.lines.filter_map { _1[%r{db/seeds\.rb:(\d+):}, 1] }, out + err
    end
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
