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

  def test_such_a_slice_as_an_argument
    handed = "Cannot pass a value of type `(::String | nil)` as an argument of type `::string`"
    ["put(1, «digest[0, 8]»)\n", "\"a\" + «note[..20]»\n", "File.join(dir, «digest[0, 2]», digest)\n"].each { assert known?(_1, handed), _1 }
    ["put(1, «digest[1, 8]»)\n", "\"a\" + «note[-3..]»\n", "\"a\" + «note[0]»\n", "put(note[0, 2], «note[1, 2]»)\n", "a = «note[0, 2]»\n"].each { refute known?(_1, handed), _1 }
    refute known?("put(«digest[0, 8]»)\n", "Cannot pass a value of type `(::String | nil)` as an argument of type `::Integer`")
  end

  def test_the_key_that_a_hash_hands_its_block
    text = "Hash.new { |names, id| names[id] = id.«upcase» }\n"
    assert known?(text, "Type `::Hash::_Key` does not have method `upcase`")
    assert known?(text, "Cannot pass a value of type `::Hash::_Key` as an argument of type `::String`")
    refute known?(text, "Type `::Hash[::Hash::_Key, ::String]` does not have method `upcase`")
  end

  def test_a_slice_from_the_start
    ["digest[0, 8].«size»\n", "note[0..20].«size»\n", "note[..-2].«size»\n", "note[0...3].«size»\n", "a.b[0..].«size»\n", "note.slice(0, 2).«size»\n"].each { assert known?(_1), _1 }
    assert known?("rows[0, 2].«size»\n", "Type `(::Array[::Integer] | nil)` does not have method `size`")
    ["note[0].«size»\n", "note[1..].«size»\n", "note[1, 2].«size»\n", "note[-3..].«size»\n", "note[0, -1].«size»\n", "note[0, max].«size»\n", "note[0..max].«size»\n", "note[/a/, 0].«size»\n",
     "note&.slice(0, 2).«size»\n", "note[0, 2].strip.«size»\n", "note[\"a\"].«size»\n", "note[from..3].«size»\n"].each { refute known?(_1), _1 }
    refute known?("cart[0, 2].«size»\n", "Type `(::Order | nil)` does not have method `size`")
  end

  def test_the_numbers_of_a_range_with_no_end
    number = "Type `(::Integer | nil)` does not have method `*`"
    ["(1..).each { |n| n.«*»(2) }\n", "(1..).lazy.map { |n| n «*» 2 }.first(3)\n", "(0..).step(5) { |n| n «*» 2 }\n", "(0...).step(5).find { |n| list.any? { n «*» 2 } }\n",
     "(1..).each_with_index { |n, i| n «*» i }\n"].each { assert known?(_1, number), _1 }
    ["(nil..).each { |n| n «*» 2 }\n", "(a..).each { |n| n «*» 2 }\n", "(1..).each { |n| n = b\n n «*» 2 }\n", "(1..).lazy.map { b }.each { |n| n «*» 2 }\n", "n = 1\n(1..).each { |m| n «*» 2 }\n",
     "(1..).each_slice(2) { |n| n «*» 2 }\n", "(1..).each { |m| list.each { |n| n «*» 2 } }\n", "(1..).each_with_index { |m, n| n «*» 2 }\n"].each { refute known?(_1, number), _1 }
    refute known?("(1..).each { |n| n «*» 2 }\n", number, defines: true)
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
