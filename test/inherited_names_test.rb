# frozen_string_literal: true

require "test_helper"

class InheritedNamesTest < Minitest::Test
  def read(text, above = {}, more = [])
    outlines = Sigfactory::Outline.of(text)
    names = outlines.map(&:name) + more
    Sigfactory::InheritedNames.written(outlines, ->(name) { names.include?(name) }, above).to_h { |one| [one.name, [one.superclass&.path, one.includes.map(&:path), one.extends.map(&:path)]] }
  end

  SHELF = "class Shelf\n  module Keeps; end\n  class Row; end\nend\n"

  def test_writes_a_mixin_that_only_the_superclass_holds_by_its_full_name
    assert_equal ["Shelf", ["::Shelf::Keeps"], ["::Shelf::Keeps"]], read("#{SHELF}class Till < Shelf\n  include Keeps\n  extend Keeps\nend")["Till"]
    assert_equal ["Till", ["::Shelf::Keeps"], []], read("#{SHELF}class Till < Shelf; end\nclass Box < Till\n  include Keeps\nend")["Box"]
    assert_equal ["Shelf", ["::Shelf::Keeps"], []], read("#{SHELF}module Keeps; end\nclass Till < Shelf\n  include Keeps\nend")["Till"]
  end

  def test_keeps_a_name_that_the_text_around_the_class_holds
    assert_equal ["Shelf", ["Keeps"], []], read("#{SHELF}class Till < Shelf\n  module Keeps; end\n  include Keeps\nend")["Till"]
    assert_equal ["Shelf", ["Keeps"], []], read("#{SHELF}module Yard\n  module Keeps; end\n  class Till < Shelf\n    include Keeps\n  end\nend")["Yard::Till"]
    assert_equal ["Shelf", ["::Keeps"], []], read("#{SHELF}module Keeps; end\nclass Till < Shelf\n  include ::Keeps\nend")["Till"]
    assert_equal [nil, ["Keeps"], []], read("#{SHELF}class Till\n  include Keeps\nend")["Till"]
  end

  def test_looks_only_above_the_innermost_class
    assert_equal [nil, ["Keeps"], []], read("#{SHELF}class Till < Shelf\n  class Row\n    include Keeps\n  end\nend")["Till::Row"]
  end

  def test_follows_mixins_and_scoped_names
    assert_equal [nil, ["Racks", "::Racks::Keeps"], []], read("module Racks\n  module Keeps; end\nend\nclass Till\n  include Racks\n  include Keeps\nend")["Till"]
    assert_equal [nil, ["::Shelf::Keeps"], []], read("#{SHELF}class Till < Shelf; end\nclass Box\n  include Till::Keeps\nend")["Box"]
  end

  def test_reads_a_superclass_from_the_class_around_it
    assert_equal ["::Shelf::Row", [], []], read("#{SHELF}class Till < Shelf\n  class Line < Row; end\nend")["Till::Line"]
    assert_equal ["::Shelf::Row", [], []], read("#{SHELF}class Till < Shelf\n  class Row < Row; end\nend")["Till::Row"]
  end

  def test_takes_what_is_above_from_the_booted_app
    assert_equal [nil, ["::Shelf::Keeps"], []], read("class Till\n  include Keeps\nend", { "Till" => ["Counter"], "Counter" => ["Shelf"], "Shelf" => ["Till"] }, ["Shelf::Keeps"])["Till"]
  end
end
