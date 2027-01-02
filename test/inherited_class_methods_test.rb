# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/inherited_class_methods"

class InheritedClassMethodsTest < Minitest::Test
  IVAR_LIB = <<~RUBY
    class Row
      @kinds = []
      def self.inherited(kind)
        super
        Row.kinds << kind
      end
      def self.kinds = @kinds
    end
  RUBY

  CVAR_LIB = <<~RUBY
    class Row
      class << self
        def kinds = @@kinds ||= []
        def inherited(kind)
          kinds.push(kind)
          super
        end
      end
    end
  RUBY

  def test_extracts_isolated_inherited_bases
    bases = Sigfactory::InheritedClassMethods.bases("library.rb" => IVAR_LIB)
    assert_equal 1, bases.size
    assert_equal "Row", bases.first.name
    assert_equal "kinds", bases.first.reader
    assert_equal "@kinds", bases.first.storage

    bases2 = Sigfactory::InheritedClassMethods.bases("library.rb" => CVAR_LIB)
    assert_equal 1, bases2.size
    assert_equal "Row", bases2.first.name
    assert_equal "kinds", bases2.first.reader
    assert_equal "@@kinds", bases2.first.storage
  end

  def test_rejects_library_that_reads_list_or_mutates_core
    reading = IVAR_LIB + "\nRow.kinds.each { |k| k.ring(2) }\n"
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => reading)

    extra_hook = <<~RUBY
      class Row
        @kinds = []
        def self.inherited(kind)
          super
          kind.ring(2)
          Row.kinds << kind
        end
        def self.kinds = @kinds
      end
    RUBY
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => extra_hook)

    mutated = IVAR_LIB + "\nclass Array\n  def <<(x) = x.ring(2)\nend\n"
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => mutated)

    inst_init = IVAR_LIB.sub("end\n", "  def initialize = self.class.ring(2)\nend\n")
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => inst_init)

    sub_parent = "class Parent; def self.inherited(s) = s.ring(2); end\n" + IVAR_LIB.sub("class Row", "class Row < Parent")
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => sub_parent)

    reopened = IVAR_LIB + "\nclass Row\n  def self.kinds\n    @kinds.each { |k| k.ring(2) }\n    @kinds\n  end\nend\n"
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => reopened)

    aliased_core = "Arr = Array\nclass Arr\n  def <<(x) = super\nend\n" + IVAR_LIB
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => aliased_core)

    traced = IVAR_LIB + "\nTracePoint.trace(:end) { |tp| tp.self }\n"
    assert_equal [], Sigfactory::InheritedClassMethods.bases("library.rb" => traced)
  end

  def test_safe_bases_rejects_app_reads_and_reflection
    bases = Sigfactory::InheritedClassMethods.bases("library.rb" => IVAR_LIB)
    assert_equal Set["Row"], Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "class Sale < Row\n  def self.ring(n) = n.to_s\nend\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "Row.kinds.each { |k| Clock.new(k).tick }\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "Row.subclasses\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "ObjectSpace.each_object(Class) {}\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "Row.instance_variable_get(:@kinds)\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "Row.method('kinds').call\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "class Row; @kinds; end\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "class Array; def <<(x) = super; end\n" }, bases)
    assert_equal Set.new, Sigfactory::InheritedClassMethods.safe_bases({ "lib/sale.rb" => "TracePoint.trace(:end) {}\n" }, bases)
  end
end
