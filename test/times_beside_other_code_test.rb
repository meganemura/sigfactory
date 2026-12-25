# frozen_string_literal: true
# The types of a moved time stand on what Time#change and its kin give. Most
# apps have code with a method of such a name that no time ever answers: each
# migration defines change, and an app may prepend a module of its own to a
# class of a library after the boot. Neither may take the types away, and a
# module that does answer ahead of a time does.
require_relative "test_helper"
require "sigfactory/contracts"
require "sigfactory/workspace"

class TimesBesideOtherCodeTest < Minitest::Test
  MIGRATION = "db/migrate/20250101000000_add_notes.rb"
  STREAMS = "config/initializers/streams.rb"

  SHIPPED = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activesupport/moved_times", "activesupport/zoned_reads") }
  BLOCK = "Rails.autoloaders.once.on_load(\"Streams\") { |channel| channel.prepend Quiet }\n"

  # Whether the texts beside the shop's keep the type of Time#advance, whose
  # body calls change, where the booted shop holds a module Quiet with a
  # method subscribed. The check leaves out the files of unread.
  def kept?(...) = blocked(...).none? { _1.include?("Time#advance calls change") }

  # The methods that lose their type to such texts, each with the name.
  def blocked(files, unread: {}, held: [])
    quiet = Shop.facts.namespaces.find { _1.kind == "module" }.with(name: "Quiet", includes: [], extends: [], prepends: [], defined_methods: [
      Sigfactory::Facts::Method.new(name: "subscribed", singleton: false, visibility: "public", parameters: [], attribute_writer: false)
    ])
    Dir.mktmpdir do |root|
      files.merge(unread).each do |path, code|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), code)
      end
      facts = Shop.facts.with(namespaces: [*Shop.facts.namespaces, quiet, *held], indexed: { "ActiveRecord::Migration[8.1]" => "ActiveRecord::Migration" })
      Sigfactory::Workspace.new(root, contracts: SHIPPED).send(:written_variables, files.keys, facts).keys
    end
  end

  def test_what_a_module_that_goes_in_later_holds
    whole = "module Quiet\n  def subscribed = super\nend\n"
    assert kept?({ "config/initializers/a.rb" => whole + BLOCK })
    { "the method" => whole.sub("subscribed", "change"), "a hook that writes it" => "module Quiet\n  def self.prepended(base) = base.class_eval { def change = nil }\nend\n",
      "another module" => "module Loud\n  def change = nil\nend\n\nmodule Quiet\n  include Loud\nend\n", "a module of a library" => "module Quiet\n  prepend Library::Loud\nend\n",
      "its name on another module" => "#{whole}Loud::Quiet = Library::Loud\n",
      "no module of the texts" => "",
      "a second body with the method" => "#{whole}module Quiet\n  def change = nil\nend\n" }.each do |label, text|
      refute kept?({ "config/initializers/a.rb" => text + BLOCK }), label
    end
  end

  def test_a_module_that_is_not_the_one_of_its_name
    whole = "module Quiet\n  def subscribed = super\nend\n"
    { "one that a hook may add to" => "module Quiet\n  extend Library::Hook\n  def subscribed = super\nend\n#{BLOCK}",
      "one of a library's namespace" => "#{whole}module Library\n  Rails.autoloaders.once.on_load(\"Streams\") { |channel| channel.prepend Quiet }\nend\n",
      "one by its path" => whole + BLOCK.sub("Quiet", "Library::Quiet"),
      "one that a hidden write may give" => "#{whole}Object.const_set(%w[Qui et].join, Library::Loud)\n#{BLOCK}" }.each do |label, text|
      refute kept?({ "config/initializers/a.rb" => text }), label
    end
    assert kept?({ "config/initializers/a.rb" => whole + BLOCK.sub("Quiet", "::Quiet") })
  end

  # An initializer ran at boot, and what it lets the app do later did not.
  def test_what_the_files_that_the_check_leaves_out_do_later
    clock = { "app/models/clock.rb" => "class Clock\nend\n" }
    time = "ActiveSupport::TimeWithZone"
    assert kept?(clock)
    { "a library's module" => "def self.go = #{time}.prepend(Library::Loud)", "a sent mixer" => "def self.go = #{time}.send(:include, Library::Loud)",
      "a method" => "def self.go = #{time}.class_eval { def change(*) = nil }", "a method by its name" => "def self.go = #{time}.define_method(:change) { |*| nil }",
      "a subclass" => "class Moment < #{time}\n    def change(*) = nil\n  end" }.each do |label, text|
      refute kept?(clock, unread: { "config/initializers/later.rb" => "module Later\n  #{text}\nend\n" }), label
    end
  end

  # A body asks for some of them by an alias, and a class for a new value.
  def test_what_a_later_method_answers_by_the_names_that_the_bodies_call
    clock = { "app/models/clock.rb" => "class Clock\nend\n" }
    names = { "until" => ["ActiveSupport::Duration", "ActiveSupport::TimeWithZone#-"], "in_time_zone" => ["Date", "Date#all_day"], "local" => ["Time.singleton_class", "Time#noon"],
              "new" => ["Time.singleton_class", "ActiveSupport::TimeWithZone#-"], "civil" => ["DateTime.singleton_class", "Time#next_week"], "utc" => ["Time.singleton_class", "ActiveSupport::TimeWithZone#+"] }
    asked = names.map { |name, (_, method)| "#{method} calls #{name}" }
    [["", asked], ["_other", []]].each do |suffix, found|
      lines = names.map { |name, (on, _)| "    #{on}.define_method(:#{name}#{suffix}) { |*| nil }\n" }.join
      assert_equal found, asked & blocked(clock, unread: { "config/initializers/later.rb" => "module Later\n  def self.go\n#{lines}  end\nend\n" })
    end
  end

  # The check may read the tests too, which changes nothing that they do. A
  # controller that mixes in a module of Rails leaves this rule alone to say
  # what a class is.
  def test_what_a_checked_test_does_elsewhere
    clock = { "app/models/clock.rb" => "class Clock\nend\n", "app/controllers/streams.rb" => "class Streams\n  include ActionController::Live\nend\n" }
    browser = Shop.facts.namespaces.find { _1.kind == "class" }.with(name: "Library::Browser", superclass: "Object", includes: [], extends: [], prepends: [], defined_methods: [])
    code = "module Reset\n  def reset! = nil\nend\n\nLibrary::Browser.prepend Reset\n"
    assert kept?(clock.merge("test/browser_test.rb" => code), held: [browser])
    { "a file that the boot may run" => ["app/models/browser.rb", code, [browser]], "a class that the app does not know" => ["test/browser_test.rb", code, []],
      "a second name of a time" => ["test/browser_test.rb", "Library::Browser = Time\n#{code}class Library::Browser\n  def change = nil\nend\n", [browser]],
      "a class below a time" => ["test/browser_test.rb", code, [browser.with(superclass: "Time")]],
      "a file that another loads" => ["test/browser_test.rb", "#{code}load \"test/browser_test.rb\"\n", [browser]] }.each do |label, (path, text, held)|
      refute kept?(clock.merge(path => text), held:), label
    end
  end

  # A test's method is on the test, and a prepend to the class of a browser on
  # that class.
  def test_what_the_files_that_the_check_leaves_out_do_elsewhere
    clock = { "app/models/clock.rb" => "class Clock\nend\n" }
    browser = Shop.facts.namespaces.find { _1.kind == "class" }.with(name: "Library::Browser", superclass: "Object", includes: [], extends: [], prepends: [], defined_methods: [])
    code = "module Reset\n  def reset! = nil\nend\n\nLibrary::Browser.prepend Reset\n\nclass Library::Browser\n  def change = nil\nend\n"
    assert kept?(clock, unread: { "test/browser_test.rb" => code }, held: [browser])
    { "a class that the app does not know" => [code, []], "a second name of a time" => ["Library::Browser = Time\n#{code}", [browser]],
      "a class below a time" => [code, [browser.with(superclass: "Time")]] }.each do |label, (text, held)|
      refute kept?(clock, unread: { "test/browser_test.rb" => text }, held:), label
    end
  end

  def test_a_class_that_the_booted_app_does_not_hold
    migration = "class AddNotes < ActiveRecord::Migration[8.1]\n  def change = nil\nend\n"
    assert kept?({ "db/migrate/1_add_notes.rb" => migration })
    assert kept?({ "db/migrate/1_add_notes.rb" => migration.sub("< ActiveRecord::Migration[8.1]", "< Base"), "db/base.rb" => "class Base < ActiveRecord::Migration[8.1]\nend\n" })
    { "of no known class" => migration.sub("ActiveRecord::Migration[8.1]", "Library.kind"), "of a class that no text or app shows" => migration.sub("ActiveRecord::Migration[8.1]", "Library::Kind"),
      "below a time" => migration.sub("ActiveRecord::Migration[8.1]", "ActiveSupport::TimeWithZone"),
      "whose name is given to another" => "#{migration}AddNotes = Time\n", "whose name a hidden write may give" => "#{migration}Object.const_set(:AddNotes, Time)\n",
      "whose parent's name is a time's too" => "#{migration.sub("ActiveRecord::Migration[8.1]", "Base")}class Base < ActiveRecord::Migration[8.1]\nend\nBase = Time\n",
      "with two parents" => "#{migration}class AddNotes < Time\nend\n" }.each do |label, text|
      refute kept?({ "db/migrate/1_add_notes.rb" => text }), label
    end
  end

  # What the signatures say of a time in the zone, by the method.
  def written(dir)
    status, out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, out + err
    text = File.read(File.join(dir, "sig/sigfactory/clock.rbs"))
    %w[year later month].to_h { |name| [name, text[/def #{name}: .*-> (.+)$/, 1]] }
  end

  def test_a_migration_and_a_module_of_another_class_leave_the_moved_times_typed
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\nSigfactory.check_db = true\n", mode: "a")
      File.write(File.join(dir, "app/models/clock.rb"), <<~APP)
        class Clock
          def year = Time.current.year
          def later = Time.current.advance(days: 1)
          def month = Time.current.beginning_of_month
        end
      APP
      FileUtils.mkdir_p(File.join(dir, "db/migrate"))
      File.write(File.join(dir, MIGRATION), <<~APP)
        class AddBase < ActiveRecord::Migration[8.1]
          def advance = nil
        end

        class AddNotes < AddBase
          def change
            create_table(:notes)
          end
        end
      APP
      streams = <<~APP
        module StreamsAreAuthorized
          def subscribed = super
        end

        Rails.autoloaders.once.on_load("Streams") { |channel| channel.prepend StreamsAreAuthorized }
      APP
      File.write(File.join(dir, STREAMS), streams)
      typed = { "year" => "::Integer", "later" => "::ActiveSupport::TimeWithZone", "month" => "::ActiveSupport::TimeWithZone" }
      assert_equal typed, written(dir)

      # The same module with a method that a time answers.
      File.write(File.join(dir, STREAMS), streams.sub("def subscribed = super", "def change(...) = nil"))
      found = written(dir)
      assert_equal %w[untyped untyped], found.values_at("later", "month")

      # A migration below a class that nothing shows may be any class.
      File.write(File.join(dir, STREAMS), streams)
      File.write(File.join(dir, MIGRATION), "class AddNotes < Unseen.kind\n  def change = nil\nend\n")
      assert_equal %w[untyped untyped], written(dir).values_at("later", "month")
    end
  end
end
