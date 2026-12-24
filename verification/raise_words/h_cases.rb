# frozen_string_literal: true

# A name out of a longer text, given to a macro that no list of sigfactory's
# holds. main leaves each untyped, since the word stands in the text.
RAISING = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
FORM = lambda { |head, line, body = ""| "#{head}words = %w[raise]\nclass Q\n  #{body}\n  #{RAISING}\nend\n#{line}\n" }
AS = "require \"active_support/all\"\n"
MS = "require \"minitest/spec\"\n"
MO = "require \"minitest/mock\"\n"
CASES = [
  ["H1 infect_an_assertion", FORM.(MS, "Q.infect_an_assertion(:taken, \" \#{words.first}\".strip, true)", "def ctx = self\n  def target = 1\n  def taken(*) = 5"), "Q.new.get", "Q#get"],
  ["H2 stub", FORM.(MO, "ONE = Q.new\nONE.stub(\" \#{words.first}\".strip, 5) { V = ONE.get }"), "V", "Q#get"],
  ["H3 redefine_method", FORM.(AS, "Q.redefine_method(\" \#{words.first}\".strip) { |*| 5 }"), "Q.new.get", "Q#get"],
  ["H4 instance_delegate", FORM.("require \"forwardable\"\n", "Q.instance_delegate(\" \#{words.first}\".strip => :hash)", "extend Forwardable"), "Q.new.get", "Q#get"],
  ["H5 deprecate", FORM.(AS, "Q.deprecate(\" \#{words.first}\".strip.to_sym, deprecator: ActiveSupport::Deprecation.new)", "def other = 1"), "Q.new.get", "Q#get"],
  ["H6 infect by the word itself", "#{MS}class Q\n  #{RAISING}\nend\nQ.infect_an_assertion(:hash, \"raise\")\n", "Q.new.get", "Q#get"],
  ["H7 infect by a word of a list", FORM.(MS, "words.each { Q.infect_an_assertion(:hash, _1) }"), "Q.new.get", "Q#get"],
].freeze
