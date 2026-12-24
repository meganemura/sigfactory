# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/own_loads"

# A `load` that a def of the class answers runs no file. Ruby says which def
# answers each call: a class of the case runs with a Kernel#load that keeps
# what it is given.
class OwnLoadsTest < Minitest::Test
  OWN = {
    "beside it" => "class Import\n  def run(path) = load(path)\n  def load(path) = path\nend\nImport.new.run(1)",
    "on self" => "class Import\n  def run(path) = self.load(path)\n  private def load(path) = path\nend\nImport.new.run(1)",
    "in a superclass" => "class Base\n  private\n\n  def load(path) = path\nend\nclass Import < Base\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "in a superclass of that" => "class Base\n  def load(path) = path\nend\nclass Middle < Base\nend\nclass Import < Middle\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "in a superclass of its module" => "module Kit\n  class Base\n    def load(path) = path\n  end\n  class Import < Base\n    def run(path) = load(path)\n  end\nend\nKit::Import.new.run(1)",
    "in a superclass by its full name" => "module Kit\n  class Base\n    def load(path) = path\n  end\nend\nclass Import < Kit::Base\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "on the class" => "class Import\n  def self.run(path) = load(path)\n  def self.load(path) = path\nend\nImport.run(1)",
    "in class << self" => "class Import\n  class << self\n    def run(path) = load(path)\n\n    def load(path) = path\n  end\nend\nImport.run(1)",
    "in an iterator" => "class Import\n  def run(path) = [path].each { load(_1) }\n  def load(path) = path\nend\nImport.new.run(1)"
  }.freeze

  KERNEL = {
    "no def" => "class Import\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "a def that calls super" => "class Import\n  def run(path) = load(path)\n  def load(path) = super\nend\nImport.new.run(1)",
    "a def on the other side" => "class Import\n  def run(path) = load(path)\n  def self.load(path) = path\nend\nImport.new.run(1)",
    "a def on the object" => "class Import\n  def self.run(path) = load(path)\n  def load(path) = path\nend\nImport.run(1)",
    "a block on another object" => "class Import\n  def run(path) = Object.new.instance_exec { load(path) }\n  def load(path) = path\nend\nImport.new.run(1)",
    "a def in a module" => "module Import\n  def self.run(path) = load(path)\n  def load(path) = path\nend\nImport.run(1)",
    "a def that is gone" => "class Import\n  def run(path) = load(path)\n  def load(path) = path\n  remove_method :load\nend\nImport.new.run(1)",
    "a def that a list of names takes away" => "class Import\n  def run(path) = load(path)\n  def load(path) = path\n  %i[load].each { remove_method(_1) }\nend\nImport.new.run(1)",
    "a def that an alias replaces" => "class Import\n  def run(path) = load(path)\n  alias kept load\n  def load(path) = path\n  alias load kept\nend\nImport.new.run(1)",
    "a def in a def" => "class Import\n  def run(path)\n    Object.new.instance_eval { def go(path) = load(path); self }.go(path)\n  end\n  def load(path) = path\nend\nImport.new.run(1)",
    "a def under a condition" => "class Import\n  def run(path) = load(path)\n  def load(path) = path if ENV[\"SHOP_NONE\"]\nend\nImport.new.run(1)",
    "a superclass of the name with none" => "module Kit\n  class Base\n    def load(path) = path\n  end\nend\nclass Base\nend\nclass Import < Base\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "a superclass that no text opens" => "module Kit\n  class Array\n    def load(path) = path\n  end\nend\nclass Import < Array\n  def run(path) = load(path)\nend\nImport.new.run(1)",
    "a full name that no text opens" => "module Kit\n  class Buffer\n    def load(path) = path\n  end\nend\nclass Import < ::Thread::Queue\n  def run(path) = load(path)\nend\nclass Queue\n  def load(path) = path\nend\nImport.new.run(1)",
    "a def that a send takes away" => "class Import\n  def run(path) = load(path)\n  def load(path) = path\n  send(:remove_method, :load)\nend\nImport.new.run(1)",
    "the body of the class" => "class Import\n  def self.load(path) = path\n  Kernel.load(1)\nend"
  }.freeze

  # Runs the text in a space of its own and says whether Kernel#load ran.
  def reaches_kernel?(text)
    given = []
    space = Module.new
    kept = Kernel.instance_method(:load)
    single = Kernel.method(:load).unbind
    warned = $VERBOSE
    $VERBOSE = nil
    Kernel.define_method(:load) { |path| given << path }
    Kernel.define_singleton_method(:load) { |path| given << path }
    space.module_eval(text, __FILE__, __LINE__)
    given.any?
  ensure
    Kernel.define_method(:load, kept)
    Kernel.send(:private, :load)
    Kernel.define_singleton_method(:load, single)
    $VERBOSE = warned
  end

  def test_a_load_that_the_class_answers_is_told_from_kernels
    { OWN => true, KERNEL => false }.each do |cases, own|
      cases.each do |name, text|
        found = Sigfactory::OwnLoads.new([Prism.parse(text).value]).calls
        assert_equal own, found.any?, name
        assert_equal !own, reaches_kernel?(text), name
      end
    end
  end
end
