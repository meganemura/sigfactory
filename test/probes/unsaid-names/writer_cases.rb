# frozen_string_literal: true

# A writer that no outline shows writes a variable that a reader gives. Each
# row's reader was typed from the writes that the class itself shows.
B = "  def get\n    self.name = \"a\"\n    name\n  end\n"
H = "class Q\n  def initialize = @name = 1\n  attr_reader :name\n"
CASES = [
  ["attr_writer list", "#{H}  attr_writer(*\"id name\".split)\n#{B}end\n", "Q.new.get"],
  ["attr_accessor list below", "#{H}end\nclass R < Q\n  attr_accessor(*\"id name\".split)\n#{B}end\n", "R.new.tap(&:get).name", "Q#name"],
  ["attr_writer outside", "#{H}#{B}end\nQ.attr_writer :name\n", "Q.new.get"],
  ["attr_writer class_eval", "#{H}  class_eval { attr_writer :name }\n#{B}end\n", "Q.new.get"],
  ["attr_writer sent", "#{H}  send(:attr_writer, :name)\n#{B}end\n", "Q.new.get"],
  ["attr_writer interpolated", "#{H}  %w[na].each { |x| attr_writer \"\#{x}me\" }\n#{B}end\n", "Q.new.get"],
  ["attr_writer on any", "#{H}#{B}end\nmodule Tool\n  def self.on(klass) = klass.attr_writer(:name)\nend\nTool.on(Q)\n", "Q.new.get"],
  ["attr_writer other", "#{H}  def get = name\nend\nclass Z\n  attr_writer(*\"id name\".split)\nend\n", "Q.new.get"],
  ["attr_writer literal other name", "#{H}  def get = name\n  attr_writer :other\n  send(:attr_writer, :more)\nend\n", "Q.new.get"],
  ["class side accessor", "class Q\n  class << self\n    attr_accessor :name\n  end\n  def initialize = @name = 1\n  attr_reader :name\n  def get = name\nend\n", "Q.new.get"],
]
