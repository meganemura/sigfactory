# frozen_string_literal: true

# Signatures that open a class or a module from the root inside another one.
FORMS = [] unless defined?(FORMS)
FORMS.clear
J = "require \"json\"\n"
B = "JSON.parse('1')"
INNER = "module Outer\n  class Desk\n    def label(x) = x.to_s\n    def name = \"a\"\n  end\nend\n"
CODE = "#{J}class Desk\n  attr_accessor :size\n  def initialize = @kept = #{B}\n  def label(x) = $l = x\n  def name = #{B}\n  def self.make(x) = $l = x\nend\n"
GO = "class Go\n  def run = Desk.new.label(#{B})\n  def make = Desk.make(#{B})\n  def size = Desk.new.size = #{B}\nend\n"
GS = "class Go\n  def run: () -> untyped\n  def make: () -> untyped\n  def size: () -> untyped\nend\n"
add = ->(name, code, sig, subject, value) { FORMS << [name, { "lib/desk.rb" => code + GO }, sig + GS, subject, value] }
IS = "module Outer\n  class Desk\n    def label: (untyped x) -> untyped\n    def name: () -> String\n  end\n"
add["argument", CODE + INNER, "#{IS}  class ::Desk\n    def label: (String x) -> untyped\n  end\nend\n", "x of Desk#label", "Go.new.run; !$l.is_a?(String)"]
add["result", CODE + INNER, "#{IS}  class ::Desk\n    def name: () -> String\n  end\nend\n", "the result of Desk#name", "!Desk.new.name.is_a?(String)"]
add["variable", CODE + INNER, "#{IS}  class ::Desk\n    @kept: String\n  end\nend\n", "@kept of Desk", "!Desk.new.instance_variable_get(:@kept).is_a?(String)"]
add["attribute", CODE + INNER, "#{IS}  class ::Desk\n    attr_accessor size: String\n  end\nend\n", "writer Desk#size=", "!Go.new.size.is_a?(String)"]
add["class side", CODE + INNER, "#{IS}  class ::Desk\n    def self.make: (String x) -> untyped\n  end\nend\n", "x of Desk.make", "Go.new.make; !$l.is_a?(String)"]
add["in a class", CODE + INNER, "class Go\n  class ::Desk\n    def label: (String x) -> untyped\n  end\nend\n", "x of Desk#label", "Go.new.run; !$l.is_a?(String)"]
add["two deep", CODE + INNER, "module Outer\n  module In\n    class ::Desk\n      def label: (String x) -> untyped\n    end\n  end\nend\n", "x of Desk#label", "Go.new.run; !$l.is_a?(String)"]
add["at the top", CODE + INNER, "class ::Desk\n  def label: (String x) -> untyped\nend\n", "x of Desk#label", "Go.new.run; !$l.is_a?(String)"]
add["relative, the inner one", CODE + INNER, "module Outer\n  class Desk\n    def label: (String x) -> untyped\n  end\nend\n", "x of Outer::Desk#label", "false"]
add["a path from the root", CODE + INNER + "class Other\n  def run = Outer::Desk.new.label(#{B})\nend\n", "class Go\n  class ::Outer::Desk\n    def label: (String x) -> untyped\n  end\nend\nmodule Outer\nend\n", "x of Outer::Desk#label", "$l = nil; class Outer::Desk; def label(x) = $l = x; end; Other.new.run; !$l.is_a?(String)"]
