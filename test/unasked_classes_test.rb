# frozen_string_literal: true

require "test_helper"

# The facts are read from the booted app's classes, and a class may answer
# any question in code of its own. One that does must stop nothing.
class UnaskedClassesTest < Minitest::Test
  SETTINGS = {
    "a yes to every name" => "def method_missing(name, *) = nil\n    def respond_to_missing?(*) = true",
    "an error for every name" => "def method_missing(name, *) = raise(name.to_s)\n    def respond_to_missing?(name, *) = raise(name.to_s)",
    "a record that may not be there" => "delegate_missing_to :current\n    def current = Customer.where(name: \"none\").first",
    "a name method of its own" => "def name(locale) = raise(locale.to_s)"
  }.freeze

  def test_a_class_that_answers_in_its_own_way_is_read_as_any_other
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      SETTINGS.each_with_index do |(_, body), index|
        File.write(File.join(dir, "app/models/settings#{index}.rb"), "class Settings#{index}\n  class Plan\n    def total = 1\n  end\n  class << self\n    #{body}\n  end\nend\nclass Settings#{index}::Lower < Settings#{index}\nend\n")
      end
      status, _, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      SETTINGS.each_with_index do |(way, _), index|
        assert_path_exists File.join(dir, "sig/sigfactory/settings#{index}/plan.rbs"), way
      end
    end
  end
end
