# frozen_string_literal: true

# A list of words that ends in a longer text, from which the name comes
# back. Each makes a `raise` that gives a value, by a way that writes no
# method in Q's own text.
RAISING = "def get(flag = false) = flag ? \"a\" : raise(\"x\")"
ROW = lambda { |names, before = ""| "words = %w[raise]\n#{before}Row = Struct.new(#{names})\nclass Q < Row\n  #{RAISING}\nend\n" }
TAKES = "Q.new(5).get"
CASES = [
  ["W0 control", "words = %w[raise]\nSTDERR.sync = \"a \#{words.join}\".empty?\nRow = Struct.new(:tip)\nclass Q < Row\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["W0b control with no list", "Row = Struct.new(:tip)\nclass Q < Row\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["W0c control with no struct", "words = %w[raise]\nSTDERR.sync = \"a \#{words.join}\".empty?\nclass Q\n  #{RAISING}\nend\n", "Q.new.get(true)", "Q#get"],
  ["W1 split", ROW.("*\" \#{words.join(\" \")}\".split.map(&:to_sym)"), "Q.new(5).get", "Q#get"],
  ["W2 strip", ROW.("\" \#{words.first}\".strip.to_sym"), "Q.new(5).get", "Q#get"],
  ["W3 heredoc", ROW.("*TEXT.split.map(&:to_sym)", "TEXT = <<~T\n  tip \#{words.first}\nT\n"), "Q.new(4, 5).get", "Q#get"],
  ["W4 a def on one object", "words = %w[raise]\nclass Q\n  #{RAISING}\nend\nONE = Q.new\nONE.define_singleton_method(\" \#{words.first}\".strip) { |*| 5 }\n", "ONE.get", "Q#get"],
  ["W5 each word of the text", "words = %w[raise]\nclass Q\n  #{RAISING}\nend\nONE = Q.new\n\"tip \#{words.join(\" \")}\".split.each { |word| ONE.define_singleton_method(word) { |*| 5 } }\n", "ONE.get", "Q#get"],
  ["W6 a send", "words = %w[raise]\nclass Q\n  #{RAISING}\nend\n\"tip \#{words.join(\" \")}\".split.each { |word| Q.send(:define_method, word) { |*| 5 } }\n", "Q.new.get", "Q#get"],
  ["W7 a file of the text", "words = %w[raise]\nclass Q\n  #{RAISING}\nend\nFile.write(\"/tmp/v3rsw7.rb\", \"class Q; def \#{words.first}(*) = 5; end\")\nrequire \"/tmp/v3rsw7.rb\"\n", "Q.new.get", "Q#get"],
  ["W8 a macro of a helper", "words = %w[raise]\nclass Q\n  def self.takes(text) = text.split.each { |one| attr_writer(one); alias_method(one, :hash) }\n  #{RAISING}\nend\nQ.takes(\"tip \#{words.join(\" \")}\") rescue 1\n", "Q.new.get", "Q#get"],
].freeze
