# frozen_string_literal: true

require "test_helper"

# RestKeys says which defs may give out a key of a `**rest` parameter. The
# probes of test/probes/rest-keys run such defs with a key that is a String.
class RestKeysTest < Minitest::Test
  def scan(text) = Sigfactory::RestKeys.scan(text)

  def read(use) = scan("class Q\n  def get(id, **rest, &block)\n    @id = id\n    #{use}\n  end\nend\n")

  def test_a_use_that_may_give_a_key_out_counts
    ["rest.keys.first", "rest", "other = rest", "back(rest)", "back(rest:)", "{ a: 1, **rest }", "[**rest]", "back({ **rest })", "rest.each { |key, _| back(key) }",
     "rest.fetch(:a) { |key| key }", "rest.any? { |key, _| back(key) }", "rest.count(&back)", "rest.transform_keys!(&:to_s)", "rest.merge(a: 1)", "rest.except(:a).keys",
     "rest.slice(:a).map { |key, _| key }", "[1].each { rest.keys }", "rest => { a:, **others }", "\"\#{rest}\"", "rest = rest.to_a", "->(x) { rest.to_a }", "rest&.keys", "rest.first",
     "case rest when Hash then 1 end", "rest ? rest : 1", "@rest = rest", "return rest", "[1].map { |_, **rest| rest.keys }"].each do |use|
      found = read(use)
      assert_equal "`**rest` may hold a key that is no Symbol, which the checker takes each key for, and line 4 may give one out", found.defs[2], use
      assert_includes found.lines, 3 if use == "rest"
    end
    assert_equal Set[3, 4], read("back(rest)").lines
  end

  def test_a_use_that_gives_a_value_or_hands_the_keywords_on_does_not
    ["rest[:a]", "rest.fetch(:a)", "rest.fetch(:a, 1)", "rest.dig(:a, :b)", "rest.key?(:a)", "rest.delete(:a)", "rest.size + rest.values.size", "rest.empty? ? 1 : 2", "rest[:a] = 1", "rest[:a] ||= 1",
     "rest[:a] += 1", "back(**rest)", "back(1, a: 2, **rest)", "self.class.new(**rest.except(:a))", "super(**rest)", "yield(**rest)", "rest = rest.except(:a)\n    back(**rest)", "1", "rest.slice(:a).values",
     "back { |x| x.go(**rest) }", "def other(rest) = rest.keys"].each { |use| assert_same Sigfactory::NextValues::NONE, read(use), use }
  end

  # The keys of a Hash that no `**` parameter takes are the checker's to say.
  def test_only_the_rest_of_the_keywords_counts
    ["def get(rest) = rest.keys", "def get(**) = back(**)", "def get(rest: {}) = rest.keys", "def get(*rest) = rest.first", "def get(**nil) = 1", "def get(...) = back(...)", "x = 2**3", "def get(**rest"].each do |text|
      assert_same Sigfactory::NextValues::NONE, scan(text), text
    end
  end

  def test_a_block_of_a_class_body_gives_its_lines
    found = scan("class Q\n  @kept = 1\n  define_method(:go) do |**rest|\n    back(rest.keys)\n  end\n  def one = back(1)\nend\nGO = ->(**rest) { back(rest.keys) }\n")
    assert_empty found.defs
    assert_equal Set[2, 3, 4], found.lines & Set[2, 3, 4, 6]
    assert_includes scan("GO = ->(**rest) {\n  back(rest.keys)\n}").lines, 2
  end
end
