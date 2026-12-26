# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "active_definitions"

# Loads an invented gem, paper, from a folder and asks about its methods
# before and after another file defines them again.
class ActiveDefinitionsTest < Minitest::Test
  PATH = "lib/paper_trial/sheet.rb"
  SHEET = <<~RUBY
    module PaperTrial
      class Sheet
        def fold(times) = [:folded, times]

        def crease(at) = [:creased, at]

        def tear = :torn

        def self.blank = new

        class << self
          def ruled(lines) = [new, lines]
        end

        define_method(:stamp) { :stamped }

        if RUBY_VERSION >= "3"
          def weigh = :grams
        else
          def weigh = :ounces
        end
      end

      autoload :Envelope, "paper_trial/envelope"
    end
  RUBY
  PATCH = <<~RUBY
    module PaperTrial
      module Loud
        def fold(times) = super.map(&:to_s)
      end
      Sheet.prepend(Loud)

      class Sheet
        def crease(at) = nil

        define_method(:tear) { :ripped }
      end
    end
  RUBY

  def setup
    @dir = Dir.mktmpdir
    @root = File.join(@dir, "paper-1.0.0")
    @file = File.join(@root, PATH)
    FileUtils.mkdir_p(File.dirname(@file))
    File.write(@file, SHEET)
    load @file
    @roots = [["#{@root}/", "paper"]]
    @lock = MethodDigests.methods(SHEET).to_h do |method|
      ["paper #{PATH} #{method.key}", { "markers" => ["a line"], "reviewed" => { method.digest => "paper-1.0.0" } }]
    end
  end

  def teardown
    Object.send(:remove_const, :PaperTrial)
    FileUtils.remove_entry(@dir)
  end

  def states(lock = @lock) = ActiveDefinitions.findings(lock, roots: @roots).to_h { [_1.key.split(" ", 3).last, _1.state] }

  def test_each_listed_method_is_the_one_its_owner_answers_with
    assert_equal({ "PaperTrial::Sheet#fold@0" => "active", "PaperTrial::Sheet#crease@0" => "active",
                   "PaperTrial::Sheet#tear@0" => "active", "PaperTrial::Sheet.blank@0" => "active",
                   "PaperTrial::Sheet::<<self#ruled@0" => "active",
                   "PaperTrial::Sheet#weigh@0" => "active", "PaperTrial::Sheet#weigh@1" => "inactive" }, states)
  end

  def test_a_prepended_module_a_second_def_and_a_define_method_displace_the_listed_one
    patch = File.join(@dir, "patch.rb")
    File.write(patch, PATCH)
    load patch
    findings = ActiveDefinitions.findings(@lock, roots: @roots).to_h { [_1.key.split(" ", 3).last, _1] }
    assert_equal "displaced", findings.fetch("PaperTrial::Sheet#fold@0").state
    assert_match(/PaperTrial::Loud is prepended and answers first, at .*patch\.rb:3/, findings.fetch("PaperTrial::Sheet#fold@0").detail)
    assert_equal "displaced", findings.fetch("PaperTrial::Sheet#crease@0").state
    assert_match(/defined again at .*patch\.rb:8/, findings.fetch("PaperTrial::Sheet#crease@0").detail)
    assert_equal "displaced", findings.fetch("PaperTrial::Sheet#tear@0").state
    assert_equal "active", findings.fetch("PaperTrial::Sheet.blank@0").state
    summary = ActiveDefinitions.summary(findings.values)
    assert_equal({ "active" => 3, "displaced" => 3, "inactive" => 1 }, summary.fetch("states"))
    assert_equal %w[crease fold tear], summary.fetch("displaced").keys.map { _1[/#(\w+)@/, 1] }.sort
  end

  # A process holds one arm of an `if`, so a contract that reads both arms
  # stands on the one that answers. A def that the file writes again below
  # is displaced all the same.
  def test_the_other_arm_of_an_if_displaces_nothing_where_both_are_reached
    reached = @lock.to_h { |key, entry| [key, entry.fetch("reviewed").keys.first] }
    asked = ->(given) { ActiveDefinitions.findings(@lock, roots: @roots, reached: given).to_h { [_1.key.split(" ", 3).last, _1.state] }.values_at("PaperTrial::Sheet#weigh@0", "PaperTrial::Sheet#weigh@1") }
    assert_equal %w[active inactive], asked.(reached)
    assert_equal %w[unreached displaced], asked.(reached.reject { |key, _| key.end_with?("weigh@0") })

    source = "class Sheet\n  if A\n    def weigh = 1\n  else\n    def weigh = 2\n  end\n  def weigh = 3\nend\n"
    assert ActiveDefinitions.other_arm?(source, "Sheet#weigh@1", "Sheet#weigh@0")
    refute ActiveDefinitions.other_arm?(source, "Sheet#weigh@0", "Sheet#weigh@2")
  end

  # A gem that prepends a module of its own to its class, as Active Support
  # prepends LocalCache to MemoryStore, leaves the class's def standing
  # where the module's def is a reached method of the lock with a reviewed
  # body: a contract then reads both.
  def test_a_prepended_def_that_is_reached_and_reviewed_leaves_the_listed_one_active
    loud = "lib/paper_trial/loud.rb"
    text = "module PaperTrial\n  module Loud\n    def fold(times) = super.map(&:to_s)\n  end\n  Sheet.prepend(Loud)\nend\n"
    File.write(File.join(@root, loud), text)
    load File.join(@root, loud)
    fold = "paper #{PATH} PaperTrial::Sheet#fold@0"
    prepended = MethodDigests.methods(text).first
    ahead = "paper #{loud} #{prepended.key}"
    reached = { fold => @lock.fetch(fold).fetch("reviewed").keys.first, ahead => prepended.digest }
    reviewed = @lock.merge(ahead => { "markers" => ["a line"], "reviewed" => { prepended.digest => "paper-1.0.0" } })

    assert_equal "active", ActiveDefinitions.finding(fold, reviewed, @roots, reached).state
    # Unread, or not reached on this lock, or with no list of reached
    # methods, the prepended def still displaces the listed one.
    unread = ActiveDefinitions.finding(fold, @lock, @roots, reached)
    assert_equal "displaced", unread.state
    assert_match(/PaperTrial::Loud is prepended and answers first, at .*loud\.rb:3/, unread.detail)
    assert_equal "displaced", ActiveDefinitions.finding(fold, reviewed, @roots, reached.except(ahead)).state
    assert_equal "displaced", ActiveDefinitions.finding(fold, reviewed, @roots).state
    assert_equal "displaced", ActiveDefinitions.finding(fold, reviewed, @roots, reached.merge(ahead => "c" * 64)).state
  end

  # A file that aliases a def and then defines the name again around it, as
  # Active Support does with html_escape, still runs the first def, by the
  # alias. It stands for a reached method until another file writes the
  # alias's name again.
  def test_a_def_that_its_own_file_keeps_under_an_alias_is_active
    path = "lib/paper_trial/cutter.rb"
    text = <<~RUBY
      module PaperTrial
        class Cutter
          def cut(at) = [:cut, at]
          alias :plain_cut :cut

          def cut(at) = plain_cut(at).reverse

          def trim(at) = [:trim, at]

          def trim(at) = [:trimmed, at]
        end
      end
    RUBY
    file = File.join(@root, path)
    File.write(file, text)
    capture_io { load file }
    methods = MethodDigests.methods(text).to_h { ["paper #{path} #{_1.key}", _1.digest] }
    lock = methods.transform_values { { "markers" => ["a line"], "reviewed" => { _1 => "paper-1.0.0" } } }
    first, second, trimmed = %w[cut@0 cut@1 trim@0].map { "paper #{path} PaperTrial::Cutter##{_1}" }

    assert_equal(%w[active active displaced], [first, second, trimmed].map { ActiveDefinitions.finding(_1, lock, @roots, methods).state })
    # Another body than the archive's, or no list of reached methods.
    assert_equal "displaced", ActiveDefinitions.finding(first, lock, @roots, methods.merge(first => "c" * 64)).state
    assert_equal "inactive", ActiveDefinitions.finding(first, lock, @roots).state

    patch = File.join(@dir, "cutter_patch.rb")
    File.write(patch, "class PaperTrial::Cutter\n  def plain_cut(at) = nil\nend\n")
    capture_io { load patch }
    assert_equal(%w[displaced active], [first, second].map { ActiveDefinitions.finding(_1, lock, @roots, methods).state })
  end

  # define_method in a reviewed def of another name makes a method whose
  # body no review read, though its source line sits in the reviewed def.
  def test_a_prepended_method_made_inside_a_reviewed_def_of_another_name_displaces
    quiet = "lib/paper_trial/quiet.rb"
    text = "module PaperTrial\n  module Quiet\n    def self.install(mod)\n      mod.define_method(:fold) { |*| :other }\n    end\n  end\n  Quiet.install(Quiet)\n  Sheet.prepend(Quiet)\nend\n"
    File.write(File.join(@root, quiet), text)
    load File.join(@root, quiet)
    fold = "paper #{PATH} PaperTrial::Sheet#fold@0"
    install = MethodDigests.methods(text).first
    ahead = "paper #{quiet} #{install.key}"
    reached = { fold => @lock.fetch(fold).fetch("reviewed").keys.first, ahead => install.digest }
    reviewed = @lock.merge(ahead => { "markers" => ["a line"], "reviewed" => { install.digest => "paper-1.0.0" } })
    finding = ActiveDefinitions.finding(fold, reviewed, @roots, reached)
    assert_equal "displaced", finding.state
    assert_match(/PaperTrial::Quiet is prepended and answers first, at .*quiet\.rb:4/, finding.detail)
  end

  def test_an_installed_body_that_is_not_on_the_list_is_unlisted
    key = "paper #{PATH} PaperTrial::Sheet#fold@0"
    finding = ActiveDefinitions.finding(key, @lock.merge(key => { "markers" => ["a line"], "reviewed" => { "a" * 64 => "paper-0.9.0" } }), @roots)
    assert_equal "unlisted", finding.state
    assert_match(/the installed body \h{12} at .*sheet\.rb:3 is not on the list/, finding.detail)
  end

  # The list also holds what another lock's markers sit in. On this lock
  # the name can be made in another way, which displaces nothing.
  def test_a_listed_method_that_the_lock_does_not_reach_is_unreached_whatever_answers
    patch = File.join(@dir, "patch.rb")
    File.write(patch, PATCH)
    load patch
    blank = "paper #{PATH} PaperTrial::Sheet.blank@0"
    reached = { blank => @lock.fetch(blank).fetch("reviewed").keys.first }
    findings = ActiveDefinitions.findings(@lock, roots: @roots, reached:)
    assert_equal({ "active" => 1, "unreached" => 6 }, ActiveDefinitions.summary(findings).fetch("states"))
    assert_empty ActiveDefinitions.summary(findings).fetch("displaced")
  end

  def test_a_reached_method_is_active_only_with_the_body_of_the_archive
    fold, crease, first, second = %w[#fold@0 #crease@0 #weigh@0 #weigh@1].map { "paper #{PATH} PaperTrial::Sheet#{_1}" }
    digest = ->(key) { @lock.fetch(key).fetch("reviewed").keys.first }
    reached = { fold => digest.(fold), crease => "b" * 64, second => digest.(second) }
    found = ActiveDefinitions.findings(@lock, roots: @roots, reached:).to_h { [_1.key, _1] }
    assert_equal "active", found.fetch(fold).state
    assert_equal "displaced", found.fetch(crease).state
    assert_match(/the installed body \h{12} at .*sheet\.rb:5 is not the body b{12} of the gem's archive/, found.fetch(crease).detail)
    # The marker sits in the second def of the name, and the first one runs.
    assert_equal "displaced", found.fetch(second).state
    assert_equal "#{first.split(' ', 3).last} answers", found.fetch(second).detail
    assert_equal "unreached", found.fetch(first).state
  end

  def test_a_reached_method_that_is_not_on_the_list_yet_has_a_finding
    fold = "paper #{PATH} PaperTrial::Sheet#fold@0"
    reached = { fold => @lock.fetch(fold).fetch("reviewed").keys.first }
    assert_equal [[fold, "unlisted"]], ActiveDefinitions.findings({}, roots: @roots, reached:).map { [_1.key, _1.state] }
  end

  def test_the_reached_methods_are_read_from_lines_of_key_and_digest
    file = File.join(@dir, "reached")
    File.write(file, @lock.map { |key, entry| "#{key} #{entry.fetch('reviewed').keys.first}\n" }.join)
    assert_equal @lock.transform_values { _1.fetch("reviewed").keys.first }, ActiveDefinitions.reached(file)
  end

  def test_the_same_path_in_another_gem_is_not_the_listed_file
    assert_equal "displaced", ActiveDefinitions.finding("paper #{PATH} PaperTrial::Sheet#fold@0", @lock, [["#{@root}/", "cardboard"]]).state
  end

  def test_what_is_not_loaded_is_absent_and_nothing_is_loaded_to_find_out
    entry = { "markers" => ["a line"], "reviewed" => { "a" * 64 => "paper-1.0.0" } }
    lock = { "paper lib/paper_trial/envelope.rb PaperTrial::Envelope#seal@0" => entry,
             "paper lib/paper_trial/box.rb PaperTrial::Box#close@0" => entry }
    assert_equal %w[absent absent], ActiveDefinitions.findings(lock, roots: @roots).map(&:state)
    assert PaperTrial.autoload?(:Envelope), "the check must not load what it asks about"
  end

  def test_a_key_that_names_no_owner_is_unsettled
    entry = { "markers" => ["a line"], "reviewed" => { "a" * 64 => "paper-1.0.0" } }
    lock = { "paper #{PATH} #helper@0" => entry, "paper #{PATH} PaperTrial::Sheet#stamp_twice@0" => entry,
             "paper #{PATH} PaperTrial::Sheet#freeze@0" => entry }
    assert_equal %w[unsettled unsettled unsettled], ActiveDefinitions.findings(lock, roots: @roots).map(&:state)
  end
end
