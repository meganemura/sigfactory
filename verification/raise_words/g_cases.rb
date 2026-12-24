# frozen_string_literal: true

# The same list of words, where a macro of a library writes the method.
RAISING = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
FORM = lambda { |head, macro, body = ""| "#{head}words = %w[raise]\nclass Q\n  #{body}\n  #{RAISING}\nend\nQ.#{macro}\n" }
FWD = "require \"forwardable\"\n"
AS = "require \"active_support/all\"\n"
CASES = [
  ["G0 control", FORM.(FWD, "extend(Forwardable)") + "STDERR.sync = \"a \#{words.join}\".empty?\n", "Q.new.get(true)", "Q#get"],
  ["G0b control", FORM.(AS, "name") + "STDERR.sync = \"a \#{words.join}\".empty?\n", "Q.new.get(true)", "Q#get"],
  ["G1 def_delegator", FORM.(FWD, "def_delegator(:hash, :hash, \" \#{words.first}\".strip)", "extend Forwardable"), "Q.new.get", "Q#get"],
  ["G2 def_delegators", FORM.(FWD, "def_delegators(:hash, *\"abs \#{words.first}\".split)", "extend Forwardable"), "Q.new.get", "Q#get"],
  ["G3 class_attribute", FORM.(AS, "class_attribute(\" \#{words.first}\".strip)"), "Q.new.get", "Q#get"],
  ["G4 config_accessor", FORM.(AS, "include(ActiveSupport::Configurable); Q.config_accessor(\" \#{words.first}\".strip)"), "Q.new.get", "Q#get"],
  ["G5 delegate", FORM.(AS, "delegate(*\"abs \#{words.first}\".split, to: :hash)"), "Q.new.get", "Q#get"],
  ["G6 thread_mattr_accessor", FORM.(AS, "thread_mattr_accessor(\" \#{words.first}\".strip)"), "Q.new.get", "Q#get"],
  ["G7 attr_internal", FORM.(AS, "attr_internal(\" \#{words.first}\".strip)"), "Q.new.get", "Q#get"],
  ["G8 alias_attribute", FORM.(AS, "alias_attribute(\" \#{words.first}\".strip, :hash)"), "Q.new.get", "Q#get"],
  ["G9 a macro nobody knows", FORM.("", "takes(\" \#{words.first}\".strip)"), "1", "Q#get"],
  ["G10 the same with no list", "class Q\n  #{RAISING}\nend\nQ.takes(\"raise\")\n", "1", "Q#get"],
].freeze
