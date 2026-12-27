# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"

# Only the immediate process call of a confirmed Rails mailbox example.
class MailboxCallsTest < Minitest::Test
  PATH = "spec/mailboxes/notice_spec.rb"
  Space = Data.define(:name, :kind, :superclass, :includes)
  Ref = Data.define(:path)

  def writes(statement, setup: "", support: "", included: true)
    text = <<~SPEC
      RSpec.describe Notice, type: :mailbox do
        #{setup}
        it do
          #{statement}
        end
      end
    SPEC
    texts = { PATH => text, "lib/other.rb" => support }
    definitions = Sigfactory::Redefined.definitions(texts)
    name = Sigfactory::Specs.name(PATH, 1)
    mods = included ? [Ref.new("RSpec::Rails::MailboxExampleGroup")] : []
    space = Space.new(name, "class", Ref.new("::RSpec::Core::ExampleGroup"), mods)
    groups = Sigfactory::Workspace.mailboxes([space], texts, definitions)
    places = Sigfactory::Workspace.mailbox_calls(PATH, text, groups)
    Sigfactory::Outline.calls(text, ["process"], mailbox: places)
  end

  def test_only_direct_calls_on_an_established_group
    assert_empty writes("process(letter)")
    assert_empty writes("receipt = process(letter)")
    assert_equal ["process"], writes("process(letter)", included: false)
    ["mailer.process(:quiet)", "process(letter); mailer.process(:quiet)",
     "mailer.instance_exec { process(:quiet) }", "other { process(:quiet) }",
     "process(process(:quiet))", "send(:process, :quiet)"].each do |call|
      assert_equal ["process"], writes(call), call
    end
  end

  def test_another_body_can_change_self
    ["def self.it(&b) = QuietMailer.new.instance_exec(&b)",
     "define_singleton_method(:it) { |&b| QuietMailer.new.instance_exec(&b) }",
     "alias_method :it, :run_elsewhere"].each do |code|
      assert_equal ["process"], writes("process(:quiet)", setup: code), code
    end
    assert_equal ["process"], writes("process(:quiet)", setup: "extend Other",
                                      support: "module Other; def it(&b) = QuietMailer.new.instance_exec(&b); end")
    assert_equal ["process"], writes("process(:quiet)", support: "def RSpec.describe(*, &b) = QuietMailer.new.instance_exec(&b)")
    assert_equal ["process"], writes("process(:quiet)", support: "RSpec = CustomRunner")
    assert_equal ["process"], writes("process(:quiet)", setup: "before { QuietMailer.new.instance_exec(&RSpec.current_example.example_block) }")
    assert_equal ["process"], writes("process(:quiet)", support: "RSpec.configure { |c| c.before { |e| QuietMailer.new.instance_exec(&e.instance_variable_get(:@example_block)) } }")
  end

  def test_only_a_checked_rails_mailbox_group_keeps_the_mailer_type
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub(%(require "action_cable/engine"\n),
                                                         %(require "action_cable/engine"\nrequire "active_storage/engine"\nrequire "action_mailbox/engine"\n)))
      helper = "spec/rails_helper.rb"
      FileUtils.mkdir_p(File.join(dir, "spec/mailboxes"))
      File.write(File.join(dir, helper), "require \"rspec/rails\"\n")
      File.write(File.join(dir, ".rspec"), "--require rails_helper\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_tests = true\n", mode: "a")
      source = <<~SPEC
        RSpec.describe "notice", type: :mailbox do
          it do
            mail = process(:quiet)
          end
        end
      SPEC
      File.write(File.join(dir, PATH), source)
      status, out, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, [out, err].join("\n")
      facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
      writer = lambda do |text, known = facts|
        File.write(File.join(dir, PATH), text)
        Sigfactory::Workspace.new(dir).written_variables([helper, PATH], known)["process"]
      end
      assert_nil writer.call(source)
      assert_equal PATH, writer.call(source, facts.with(test_libraries: []))
      changed = facts.test_libraries.map { |lib| lib.with(group_bodies: lib.group_bodies.map { _1.with(digest: "0" * 64) }) }
      assert_equal PATH, writer.call(source, facts.with(test_libraries: changed))
      assert_equal PATH, writer.call(source.sub(":mailbox", ":mailer"))
      assert_equal PATH, writer.call(source.sub("  it do", "  def self.it(&b) = QuietMailer.new.instance_exec(&b)\n  it do"))
      assert_equal PATH, writer.call(source.sub("process(:quiet)", "QuietMailer.new.process(:quiet)"))
    end
  end
end
