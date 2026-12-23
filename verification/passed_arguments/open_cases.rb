# frozen_string_literal: true
N = "class Keep\n  attr_reader :of\n  def initialize(of) = @of = of\nend\n"
CASES = [["generic of the app", "#{N}class Array\n  def go = Keep.new(self)\nend\n", "[1].go.of", "Keep#of"],
         ["a builder of any name", "#{N}class Q\n  def go(xml = Doc.build) = xml.count { Keep.new(self) }\nend\n", "1", "Keep#of"],
         ["literal key twice", "class Box\n  def one\n    n = 1\n    2.times { n = :s }\n    stow(label: 1, label: n)\n  end\n\n  private\n\n  def stow(label: 1) = label\nend\n", "Box.new.one", "Box#stow"]].freeze
