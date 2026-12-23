# frozen_string_literal: true

require "test_helper"

# The refusals of a nil on what a match gave.
class MatchValuesTest < Minitest::Test
  # The place of the call is written as «name».
  def given?(text, matches: false)
    at = text.index("«") or raise "no place"
    plain = text.delete("«»")
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: text[0...at].count("\n") + 1, column: at - (text[0...at].rindex("\n") || -1) - 1, severity: "error", id: "Ruby::NoMethod",
                                     message: "Type `(::String | nil)` does not have method `x`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::MatchValues.new(-> { matches }) { plain }.given?(row)
  end

  def test_behind_a_match_its_variables_hold_strings
    ["return unless line =~ /(a+)b/\nput($1.«upcase»)\n",
     "return unless line =~ /a/\nfront, back = $`, $'\nline = front\nif back.«size» > 0\n  1\nend\n",
     "WORD = /\\B(@\#{NAME})\\b/o\nwhile line\n  return unless line.text =~ WORD\n  a, word = $`, $1\n  line.text = a\n  find { word[1..] && word.«size» }\nend\n",
     "if line && /(a)/ =~ line\n  $1.«upcase»\nend\n",
     "line =~ /(a)/ && $1.«upcase»\n",
     "raise \"no\" unless line =~ /a/\n$&.«upcase»\n"].each { assert given?(_1), _1 }
  end

  # Each of these can read a nil, or the text does not say.
  def test_a_way_to_a_nil_is_a_finding
    ["$1.«upcase»\n", "line =~ /(a)/\n$1.«upcase»\n", "return if line =~ /(a)/\n$1.«upcase»\n", "log unless line =~ /(a)/\n$1.«upcase»\n",
     "return unless line =~ /(a)?/\n$1.«upcase»\n", "return unless line =~ /(a)/\n$2.«upcase»\n", "return unless line =~ PATTERN\n$1.«upcase»\n",
     "return unless line =~ /(a)/\ngo\n$1.«upcase»\n", "return unless line =~ /(a)/\nput(line.sub(\"a\", \"\"), $1.«upcase»)\n", "return unless line =~ /(a)/\n3.times { $1.«upcase» }\n",
     "return unless line =~ /(a)/ || go\n$1.«upcase»\n", "return unless line =~ /(a)/ && other =~ /b/\n$1.«upcase»\n",
     "if line =~ /(a)/\n  1\nelse\n  $1.«upcase»\nend\n", "return unless line =~ /(a)/\nword = $1\nword = nil if go\nword.«upcase»\n",
     "return unless line =~ /(a)/\nword = $1 if go\nword.«upcase»\n", "return unless line =~ /(a)/\ndef a = $1.«upcase»\n",
     "WORD = /(a)/\nWORD = /(a)?/\nreturn unless line =~ WORD\n$1.«upcase»\n", "return unless line =~ /\#{b}(a)/\n$1.«upcase»\n"].each { refute given?(_1), _1 }
    refute given?("return unless line =~ /(a)/\n$1.«upcase»\n", matches: true)
  end

  # What Ruby gives for each text is the measure: a group read as always
  # there is nil for no text that matches.
  def test_a_group_is_always_there_only_where_every_match_gives_it
    texts = ["", "a", "b", "ab", "ba", "aab", "abb", "(", "|", "a]b"]
    patterns = ["(a)", "(a)?", "(a)*b", "(a){0,1}b", "(a)+b", "(a|b)", "(a)|b", "((a)|b)", "(?:(a)|b)", "(?:(a)b)?", "((a)b)?", "(a)(b)?", "(?!(a))b", "(?=(a))a", "\\((a)?", "[(|](b)?", "[(]?(a)",
                "(a(b)?)", "((?:a|b)+)", "(a|)b", "(a)\\|?", "(?:a|b)(b)", "(?:a(b)|a)", "((a)*)", "[\\]](b)"]
    patterns.each do |source|
      (1..2).each do |number|
        nils = texts.any? { |text| (found = Regexp.new(source).match(text)) && found[number].nil? }
        seen = Sigfactory::MatchValues.always?(source, number)
        exists = number <= source.gsub(/\\.|\[\\?.[^\]]*\]/, "").scan(/\((?!\?)/).size
        assert_equal exists && !nils, seen, "#{source} #{number}"
      end
    end
  end
end
