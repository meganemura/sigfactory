# frozen_string_literal: true
CON = "require \"active_support/concern\"\nmodule M\n  extend ActiveSupport::Concern\n  class_methods do\n    def x = 's'\n  end\nend\n"

# The block of class_methods is the body of the concern's own module, so a def
# there takes the place of no method of the same name elsewhere.
CASES = [
  ["C0 control, unrelated class", "#{CON}class D\n  def x = 1\nend\n", "D.new.x", "D#x"],
  ["C1 includes it, own def", "#{CON}class D\n  include M\n  def self.x = 1\nend\n", "D.x", "D.x"],
  ["C2 superclass, sub includes", "#{CON}class D\n  def self.x = 1\nend\nclass E < D\n  include M\nend\n", "[D, E].last.x", "D.x"],
  ["C3 prepended", "#{CON}class D\n  def self.x = 1\nend\nclass D\n  prepend M\nend\n", "D.x", "D.x"],
  ["C4 ClassMethods prepended", "#{CON}class D\n  def self.x = 1\nend\nD.singleton_class.prepend(M::ClassMethods)\n", "D.x", "D.x"],
  ["C5 another class_methods", "module W\n  def class_methods(&b) = D.class_eval(&b)\nend\nclass D\n  def x = 1\nend\nmodule M\n  extend W\n  class_methods { def x = 's' }\nend\n", "D.new.x", "D#x"],
  ["C6 ClassMethods is another module", "require \"active_support/concern\"\nmodule N\n  def x = 1\nend\nmodule M\n  extend ActiveSupport::Concern\n  ClassMethods = N\n  class_methods do\n    def x = 's'\n  end\nend\nclass D\n  include N\nend\n", "D.new.x", "N#x"],
  ["C7 two blocks", "#{CON}module M\n  class_methods do\n    def x = 1\n  end\nend\nclass D\n  include M\nend\n", "D.x", "M::ClassMethods#x"],
  ["C8 module and block", "require \"active_support/concern\"\nmodule M\n  extend ActiveSupport::Concern\n  module ClassMethods\n    def x = 1\n  end\n  class_methods do\n    def x = 's'\n  end\nend\nclass D\n  include M\nend\n", "D.x", "M::ClassMethods#x"],
  ["C9 patched class_methods", "#{CON.sub("module M", "module ActiveSupport::Concern\n  def class_methods(&b) = D.class_eval(&b)\nend\nclass D\n  def x = 1\nend\nmodule M")}", "D.new.x", "D#x"]
].freeze
