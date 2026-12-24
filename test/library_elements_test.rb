# frozen_string_literal: true

# The names that a library sends and that its texts settle all the same: an
# element of a constant's hash, and what a method answers.
require "test_helper"
require "sigfactory/library_calls"

class LibraryElementsTest < Minitest::Test
  CALLS = Sigfactory::LibraryCalls
  PAGER = "class Pager\n  DEFAULT = { limit: 20, count: [:all] }\nend\n"
  EXTRA = "class Pager\n  DEFAULT[:search] ||= :search\n  module Extra\n    def go(model, term) = model.send(DEFAULT[:search], term)\n  end\nend\n"

  # What the calls of the first text pass to an app's `load`, where the
  # libraries are all of the texts.
  def passed(text, *others)
    shared = CALLS.shared([text, *others])
    values = Sigfactory::LibraryValues.none(["load"])
    CALLS.in(text, { "load" => ["Page"] }, Set["Object"], CALLS::SENDS, values, [//], shared.tables, shared.injectors).fetch("load", [])
  end

  def test_an_element_that_every_text_writes_out
    assert_empty passed(EXTRA, PAGER)
    # Another library's constant of the name, and other keys of this one.
    ["class Kit\n  DEFAULT = pick\nend\n", "class Kit\n  DEFAULT = {}\n  DEFAULT[:search] = pick\nend\n", "class Pager\n  DEFAULT[:limit] = pick\nend\n",
     "class Pager\n  def all = DEFAULT.merge(more)\nend\n", "Pager::DEFAULT[:search] = :find\n", "module Kit\n  class Conf\n    DEFAULT = new\n  end\n  Conf::DEFAULT.make\nend\n"].each { assert_empty passed(EXTRA, PAGER, _1), _1 }
  end

  def test_an_element_that_some_text_computes
    ["Pager::DEFAULT[:search] = pick\n", "class Pager\n  DEFAULT[:search] ||= pick\nend\n", "class Pager\n  DEFAULT.merge!(more)\nend\n", "class Pager\n  DEFAULT[key] = pick\nend\n",
     "self.class::DEFAULT[:search] = pick\n", "Sub::DEFAULT[:search] = pick\n", "class Sub < Pager\n  DEFAULT[:search] = pick\nend\n", "Pager::DEFAULT = pick\n", "Pager.const_set(:DEFAULT, pick)\n",
     "Pager.const_get(:DEFAULT)[:search] = pick\n", "class Pager\n  DEFAULT[:search], x = pick\nend\n", "class Pager\n  DEFAULT = { **more }\nend\n", "class Pager\n  DEFAULT = Kit.new\nend\n", "class Pager\n  DEFAULT = { search: pick }\nend\n",
     "class Pager\n  DEFAULT.default_proc = pick\nend\n", "class Pager\n  module Extra\n    DEFAULT = pick\n  end\nend\n"].each { assert_equal [[nil]], passed(EXTRA, PAGER, _1), _1 }
    # Nothing says whose constant it is.
    assert_equal [[nil]], passed(EXTRA.sub("class Pager\n  DEFAULT[:search] ||= :search", "class Sub < Pager"), PAGER, "class Kit\n  DEFAULT = pick\nend\n")
    assert_equal [[nil]], passed(EXTRA)
  end

  def test_an_element_by_a_key_that_is_computed
    text = "class Pager\n  DEFAULT = { after: :>, before: :< }.freeze\n  def go(a, b) = b.each { |key| a.send(DEFAULT[key], b) }\nend\n"
    assert_empty passed(text)
    assert_empty passed(text, "class Kit\n  DEFAULT = pick\n  DEFAULT[:a] = pick\nend\n")
    assert_equal [[nil]], passed(text, "class Pager\n  DEFAULT[:a] = pick\nend\n")
  end

  def test_a_method_that_answers_a_name
    text = "x.__send__(Kit.last_handler.should_method, y)\n"
    handler = "class Good\n  def self.should_method = :should\nend\nclass Bad\n  def self.should_method\n    :should_not\n  end\nend\n"
    assert_empty passed(text, handler)
    ["def should_method = pick\n", "def should_method\n  return pick if x\n  :a\nend\n", "attr_accessor :should_method\n", "define_method(\"should_method\") { pick }\n", "@@x.instance_variable_set(:@should_method, 1)\n", "def should_method; end\n"].each { assert_equal [[nil]], passed(text, handler, _1), _1 }
    assert_equal [[nil]], passed(text)
    assert_equal [[nil]], passed("x.__send__(Kit.last_handler.should_method(z), y)\n", handler)
  end

  # The answers go through JSON in the app's cache.
  def test_the_answers_come_back_as_they_were
    shared = CALLS.shared([EXTRA, PAGER])
    assert_equal shared.tables, CALLS::Shared.from(JSON.parse(JSON.generate(shared.kept))).tables
    assert_includes shared.tables.values, true
  end
end
