# frozen_string_literal: true

# A cycle of two variables, one written in a module and one in the class that holds it. The write in the
# module waits for the other's type, and the other never gets one, so the write is left out and the
# variable keeps the type of its other write. In the form of bin/probe; random_cycles.rb found it.
HOST = "class Fam\n  include Part\n  def initialize = @d = \"abc\"\n  def get = @c\nend\n"
LOW = "class Low < Fam\n  def set\n    @c = \"a\"\n    @d = @c ? get : public_send(:object_id)\n  end\nend\n"
CASES = [
  ["the module's write reads the host's variable", "module Part\n  def go = @c = @d.size\nend\n#{HOST}#{LOW}", "f = Fam.new; f.go; f.get", "Fam#get"],
  ["the same with a copy", "module Part\n  def go = @c = [@d]\nend\n#{HOST}#{LOW}", "f = Fam.new; f.go; f.get", "Fam#get"],
  ["the host reads by an attribute reader", "module Part\n  def go = @c = @d.size\nend\n#{HOST.sub("def get = @c", "attr_reader :c\n  def get = c")}#{LOW}", "f = Fam.new; f.go; f.get", "Fam#get"],
  ["one class, no class below", "module Part\n  def go = @c = @d.size\nend\nclass Fam\n  include Part\n  def initialize = @d = \"abc\"\n  def get = @c\n  def set\n    @c = \"a\"\n    @d = @c ? get : public_send(:object_id)\n  end\nend\n", "f = Fam.new; f.go; f.get", "Fam#get"],
  ["the class above in place of the module", "class Part\n  def go = @c = @d.size\nend\nclass Fam < Part\n  def initialize = @d = \"abc\"\n  def get = @c\nend\n#{LOW}", "f = Fam.new; f.go; f.get", "Fam#get"],
  ["both written in the module", "module Part\n  def go = @c = @d.size\n  def set\n    @c = \"a\"\n    @d = @c ? get : public_send(:object_id)\n  end\nend\n#{HOST}", "f = Fam.new; f.go; f.get", "Fam#get"]
].freeze
