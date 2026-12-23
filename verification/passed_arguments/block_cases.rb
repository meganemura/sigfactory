# frozen_string_literal: true
# A bare call in a block of Data.define, Struct.new, or class_methods, beside a private method of the name.
low = "class Low\n  def self.one = held(1)\n  def self.held(item) = item\n  private_class_method :held\nend\n"
body = "  def self.held(item) = item\n  private_class_method :held\n"
C4 = {}
C4["control data"] = ["Line = Data.define(:sku) do\n#{body}  def self.one = held(1)\nend\n", "Line.one", "Line.held"]
C4["control data, a class below"] = ["class Line < Data.define(:sku)\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\n", "Line.new(sku: 1).one", "Line#held"]
C4["data, a call in the body"] = ["Line = Data.define(:sku) do\n#{body}  KEPT = held(:odd)\n  def self.one = held(1)\nend\n", ":odd", "Line.held"]
C4["data, an instance def"] = ["Line = Data.define(:sku) do\n  def one = held(1)\n  def two(x = 1) = x.then { held(:odd) }\n  private def held(item) = item\nend\n", "Line.new(sku: 1).two", "Line#held"]
C4["data, extended twice"] = ["Line = Data.define(:sku) do\n  def one = held(1)\n  private def held(item) = item\nend\nLine.class_eval do\n  def two = held(:odd)\nend\n", "Line.new(sku: 1).two", "Line#held"]
C4["own define"] = ["#{low}class Maker\n  def self.define(*, &) = Low.class_eval(&)\nend\nLine = Maker.define(:sku) { held(:odd) }\n", "Line", "Low.held"]
C4["own Data"] = ["#{low}module Deep\n  class Data\n    def self.define(*, &) = Low.class_eval(&)\n  end\n  Line = Data.define(:sku) { held(:odd) }\nend\n", "Deep::Line", "Low.held"]
C4["Struct of another"] = ["#{low}module Deep\n  class Struct\n    def initialize(*, &) = ($got = Low.class_eval(&))\n  end\n  Line = Struct.new(:sku) { held(:odd) }\nend\n", "$got", "Low.held"]
C4["own class_methods"] = ["#{low}module Turn\n  def self.class_methods(&) = Low.class_eval(&)\n  GOT = class_methods { held(:odd) }\nend\n", "Turn::GOT", "Low.held"]
C4["data in a class with the name"] = ["class Low\n  def self.one = held(1)\n  def self.held(item) = item\n  private_class_method :held\n  Line = Data.define(:sku) do\n    def self.held(item) = item\n    KEPT = held(:odd)\n  end\nend\n", "Low.one", "Low.held"]
C4["data in a class without the name"] = ["class Low\n  def self.one = held(1)\n  def self.held(item) = item\n  private_class_method :held\n  Line = Data.define(:sku) do\n    def self.go = Low.instance_eval { held(:odd) }\n  end\nend\n", "Low::Line.go", "Low.held"]
C4["struct, a parent"] = ["class Low < Struct.new(:a) { def two = held(:odd) }\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\n", "Low.new(1).two", "Low#held"]
C4["data, a parent"] = ["Base = Data.define(:a) do\n  def two = held(:odd)\nend\nclass Low < Base\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\n", "Low.new(a: 1).two", "Low#held"]
C4["data, a parent inline"] = ["class Low < Data.define(:a) { def two = held(:odd) }\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\n", "Low.new(a: 1).two", "Low#held"]
C4["data, a parent inline, the body"] = ["class Low < Data.define(:a) { define_method(:two) { held(:odd) } }\n  def one = held(1)\n\n  private\n\n  def held(item) = item\nend\n", "Low.new(a: 1).two", "Low#held"]
C4["a nested struct in a def"] = ["class Low\n  def one = held(1)\n  def two = Struct.new(:a) { def go = held(:s) }\n\n  private\n\n  def held(item) = item\nend\n", "Low.new.one", "Low#held"]
CASES = C4.map { |n, (s, x, t)| [n, s, x, t] }.freeze
