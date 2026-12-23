# frozen_string_literal: true

require "test_helper"

# What Ruby's library does and its signatures leave out.
class LibraryGapsTest < Minitest::Test
  # The place of the diagnostic is written as «name».
  def known?(text, message = "Type `(::String | nil)` does not have method `size`", defines: false)
    at = text.index("«")
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error", id: "Ruby::NoMethod",
                                     message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::LibraryGaps.new(->(_name, _owner) { defines }) { plain }.known?(row)
  end

  RUN = "Cannot find compatible overloading of method `capture2e` of type `singleton(::Open3)`"

  def test_the_environment_of_a_process
    ["out, status = «Open3».capture2e({ \"A\" => \"1\", \"B\" => nil }, \"git\", *rest, chdir: dir)\n",
     "env = { \"A\" => \"\#{1}\" }\n«Open3».capture2e(env, \"git\")\n"].each { assert known?(_1, RUN), _1 }
    ["«Open3».capture2e(\"git\", 1)\n", "«Open3».capture2e({ \"A\" => 1 }, \"git\")\n", "«Open3».capture2e({ a: \"1\" }, \"git\")\n", "«Open3».capture2e({ \"A\" => \"1\" })\n",
     "«Open3».capture2e({ \"A\" => \"1\" }, 1)\n", "«Open3».capture2e({ \"A\" => \"1\" }, \"git\", chdri: dir)\n",
     "env = { \"A\" => \"1\" }\nenv = 1\n«Open3».capture2e(env, \"git\")\n", "def a(env) = «Open3».capture2e(env, \"git\")\n"].each { refute known?(_1, RUN), _1 }
  end

  def test_the_distance_of_two_numbers
    whole = "Cannot pass a value of type `::Integer` as an argument of type `::Float`"
    assert known?("assert_in_delta 60, seconds, «2»\n", whole)
    assert known?("assert_not_in_delta(60, seconds, «2», \"far\")\n", whole)
    refute known?("assert_in_delta 60, seconds, «\"2\"»\n", "Cannot pass a value of type `::String` as an argument of type `::Float`")
    refute known?("assert_near 60, seconds, «2»\n", whole)
    refute known?("other.assert_in_delta 60, seconds, «2»\n", whole)
    refute known?("assert_in_delta 60, seconds, wait(1, 2, «2»)\n", whole)
    refute known?("assert_in_delta 60, seconds, «2»\n", whole, defines: true)
  end

  def test_an_element_of_a_list_that_shows_one
    ["%w[a b].sample.«size»\n", "[:a, \"b\#{1}\"].first.«size»\n", "[1, 2.5].max.«size»\n", "COLORS = %w[a b].freeze\ndef a = COLORS.sample.«size»\n"].each { assert known?(_1), _1 }
    assert known?("%i[a b].last.«size»\n", "Type `(:a | :b | nil)` does not have method `size`")
    ["[].first.«size»\n", "[*list].first.«size»\n", "[a].first.«size»\n", "[nil].first.«size»\n", "%w[a b].first(0).«size»\n", "%w[a b].min { 1 }.«size»\n", "%w[a b].find.«size»\n",
     "COLORS = %w[a b]\nCOLORS.sample.«size»\n", "COLORS = [].freeze\nCOLORS.sample.«size»\n", "class A\n  COLORS = %w[a].freeze\nend\nclass B\n  COLORS = [].freeze\n  COLORS.sample.«size»\nend\n",
     "Other::COLORS.sample.«size»\n", "COLORS.sample.«size»\n"].each { refute known?(_1), _1 }
    refute known?("%w[a b].sample.«size»\n", defines: true)
    refute known?("%w[a b].sample.«size»\n", "Type `::String` does not have method `size`")
  end

  def test_the_parts_of_a_uri_with_a_host
    ["uri = URI.parse(url)\nuri.host.present? && uri.path.«size» > 1\n",
     "uri = URI.parse(url)\nif uri.host && go\n  uri.path.«size»\nend\n",
     "uri = URI.parse(url)\nif uri.is_a?(URI::HTTP) && uri.host.present?\n  uri.scheme = uri.scheme.downcase\n  uri.path = uri.path.«chomp»\nend\n",
     "uri = URI.parse(url)\nuri.scheme.«size» if uri.scheme == \"https\"\n",
     "@uri ||= URI.parse(url).tap do |uri|\n  raise unless uri.host.present? && uri.path.«split»(\"/\").none? { |part| part == \"..\" }\nend\n"].each { assert known?(_1), _1 }
    ["uri = URI.parse(url)\nuri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? || uri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? && uri.query.«size»\n",
     "uri = URI.parse(url)\nuri.is_a?(URI::HTTP) && uri.path.«size»\n", "uri = URI.parse(url)\nuri.host.present? && uri.scheme.«size»\n",
     "uri = URI.parse(url)\nif uri.host.blank?\n  uri.path.«size»\nend\n", "uri = URI.parse(url)\nif uri.host.present?\n  1\nelse\n  uri.path.«size»\nend\n",
     "uri = page\nuri.host.present? && uri.path.«size»\n", "uri = URI.parse(url)\nuri = page\nuri.host.present? && uri.path.«size»\n",
     "uri = URI.parse(url)\nuri.path = nil\nuri.host.present? && uri.path.«size»\n", "uri = URI.parse(url)\nbase = URI.parse(url)\nbase.host.present? && uri.path.«size»\n",
     "def a(uri) = uri.host.present? && uri.path.«size»\n", "URI.parse(url).tap { |uri| list.each { |uri| uri.host.present? && uri.path.«size» } }\n"].each { refute known?(_1), _1 }
  end
end
