# frozen_string_literal: true

require "minitest/autorun"
require_relative "lib_entries"

class LibEntriesTest < Minitest::Test
  def test_shared_code_that_names_no_entry_asks_for_a_row
    texts = { "web/callers.rb" => "Sigfactory::Project.open\nSigfactory::Assigned::Code.new\nSigfactory::Assigned.variables\n" }

    assert_equal ["Assigned web/callers.rb"], LibEntries.rows(texts)
  end

  def test_a_comment_names_nothing_and_a_script_in_a_string_does
    assert_empty LibEntries.rows("web/callers.rb" => "  # Sigfactory::Assigned reads it\n")
    assert_equal ["Assigned web/callers.rb"], LibEntries.rows("web/callers.rb" => %(run("Sigfactory::Assigned.variables")\n))
  end

  def test_a_file_about_one_file_of_lib_may_name_it
    paths = ["web/callers_test.rb", "graphql/arguments_conformance.rb", "contracts/gems/railties/routes/routes.rb", "contracts/shapes/data/data.rb"]

    assert_empty LibEntries.rows(paths.to_h { [_1, "Sigfactory::Assigned.variables\n"] })
    assert_equal ["Assigned contracts/shipped.rb"], LibEntries.rows("contracts/shipped.rb" => "Sigfactory::Assigned.variables\n")
  end

  def test_the_list_and_the_code_say_the_same
    problems = LibEntries.problems(["Assigned a.rb", "Needs b.rb"], ["Needs b.rb", "Stats c.rb"])

    assert_equal 2, problems.size
    assert_match(/\AAssigned a\.rb: this use of lib/, problems.first)
    assert_match(/\AStats c\.rb: no longer used/, problems.last)
  end
end
