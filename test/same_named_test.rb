# frozen_string_literal: true

require "test_helper"

class SameNamedTest < Minitest::Test
  HELD = Set["Shared", "Shared::Low", "Shared::Kept", "Crate"]

  def unplaced(*texts, templates: []) = Sigfactory::SameNamed.unplaced(texts, templates, names: Set["LIMIT"], held: HELD).to_a

  # The booted app answers for each of these.
  def test_a_read_in_a_class_that_the_boot_showed_is_placed
    [
      "class Crate\n  LIMIT = 5\n  def one = LIMIT\n  class << self\n    def two = LIMIT\n  end\nend\n",
      "module Shared\n  class Low < Crate\n    def one = [1].map { LIMIT }\n  end\nend\n",
      "class Shared::Low\n  LIMIT\nend\n",
      "Crate::LIMIT\nputs ::Shared::LIMIT, LIMIT\n",
      "class CrateTest\n  def test_one = Crate::LIMIT\nend\n",
      "module Shared\n  class Net::HTTP\n    OTHER\n  end\nend\n"
    ].each { |text| assert_empty unplaced(text), text }
  end

  def test_a_read_in_another_place_is_not
    [
      # A library's class that a module of the app opens around the read.
      "module Shared\n  class Net::HTTP\n    def one = LIMIT\n  end\nend\n",
      "module Shared\n  class ::Crate\n    def one = LIMIT\n  end\nend\n",
      "class CrateTest\n  def one = LIMIT\nend\n",
      "module Shared\n  class Unloaded < Low\n    LIMIT\n  end\nend\n",
      # Objects whose class the text does not show.
      "class Crate\n  def one\n    class << self\n      LIMIT\n    end\n  end\nend\n",
      "class Crate\n  included do\n    class << self\n      LIMIT\n    end\n  end\nend\n",
      "class Crate\n  class << Low\n    LIMIT\n  end\nend\n",
      "class Crate\n  def one = self.class::LIMIT\nend\n",
      # A path to a class of the text's own.
      "class CrateTest < Crate\nend\nCrateTest::LIMIT\n",
      "Other = Class.new(Crate)\nOther::LIMIT\n"
    ].each { |text| assert_equal ["LIMIT"], unplaced(text), text }
  end

  # Every helper stands in the view class.
  def test_a_template_reads_through_every_helper
    assert_equal ["LIMIT"], unplaced(templates: ["<%= LIMIT %>"])
    assert_empty unplaced(templates: ["<%= Crate::LIMIT %> <%= NO_LIMIT %>"])
    assert_equal ["LIMIT"], unplaced("class CrateTest < Crate\nend\n", templates: ["<%= CrateTest::LIMIT %>"])
  end
end
