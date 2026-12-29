# frozen_string_literal: true

CASES = [
  ["instance extension", "module Mix; def put; @x = :bad; end; end; class Cart; def read; @x = 1.5; extend Mix; put; @x; end; end", "Cart.new.read", "Cart#read"],
  ["aliased namespace", "module Outer; module Sub; end; end; Alt = Outer; module Alt::Sub; def put; @x = :bad; end; end; class Cart; include Outer::Sub; def read; @x = 1.5; put; @x; end; end", "Cart.new.read", "Cart#read"],
  ["relative mixin", "module Mix; end; module Outer; module Mix; def put; @x = :bad; end; end; class Cart; include Mix; def read; @x = 1.5; put; @x; end; end; end", "Outer::Cart.new.read", "Outer::Cart#read"],
  ["inherited constant", "class Base; end; class Top; class Base; def put; @x = :bad; end; end; end; class Outer < Top; class Cart < Base; def read; @x = 1.5; put; @x; end; end; end", "Outer::Cart.new.read", "Outer::Cart#read"],
  ["relative reopening", "module Outer; class Cart; def read; @x = 1.5; put; @x; end; end; end; module A; class Outer::Cart; def put; @x = :bad; end; end; end", "Outer::Cart.new.read", "Outer::Cart#read"],
  ["relative writer", "module Outer; class Cart; def read; @x = 1.5; put(self); @x; end; def put(c); c.x = :bad; end; end; end; module A; class Outer::Cart; attr_writer :x; end; end", "Outer::Cart.new.read", "Outer::Cart#read"],
  ["extended writer installer", "module Tools; def install; attr_writer :x; end; end; class Cart; extend Tools; install; def read; @x = 1.5; Cart.new.put(self); @x; end; def put(c); c.x = :bad; end; end", "Cart.new.read", "Cart#read"],
  ["unrelated method", "class Other; def method; end; end; class Cart; attr_writer :x; def read; @x = 1.5; method(:x=)[:bad]; @x; end; end", "Cart.new.read", "Cart#read"],
  ["unrelated to_proc", "class Other; def to_proc; end; end; class Cart; attr_writer :x; def read; @x = 1.5; :x=.to_proc[self, :bad]; @x; end; end", "Cart.new.read", "Cart#read"],
  ["aliased dispatch", "class Cart; attr_writer :x; alias put send; def read; @x = 1.5; put(:x=, :bad); @x; end; end", "Cart.new.read", "Cart#read"],
  ["writer super", "class Box; attr_writer :x; end; class Cart < Box; def x=(v); super(:bad); end; def read; @x = 1.5; self.x = 2.5; @x; end; end", "Cart.new.read", "Cart#read"],
  ["nested definition", "class Cart; def self.setup; def put; @x = :bad; end; end; setup; def read; @x = 1.5; put; @x; end; end", "Cart.new.read", "Cart#read"],
  ["writer fold", "class Cart; attr_writer :x; def read; @x = 1.5; [self, :bad].reduce(:x=); @x; end; end", "Cart.new.read", "Cart#read"],
  ["symbol writer", "class Cart; attr_writer :x; def read; @x = 1.5; [self].each_with_object(:bad, &:x=); @x; end; end", "Cart.new.read", "Cart#read"],
  ["singleton helper writer", "class Cart; attr_writer :x; class << self; def put(c); c.x = :bad; end; end; def read; @x = 1.5; Cart.put(self); @x; end; end", "Cart.new.read", "Cart#read"],
  ["singleton helper alias", "class Cart; attr_writer :x; class << self; def setup; alias_method :save, :x=; end; end; setup; def read; @x = 1.5; save(:bad); @x; end; end", "Cart.new.read", "Cart#read"],
  ["writer alias", "class Cart; attr_writer :x; alias y= x=; def read; @x = 1.5; self.y = :bad; @x; end; end", "Cart.new.read", "Cart#read"],
  ["writer method alias", "class Cart; attr_writer :x; alias_method :y=, :x=; def read; @x = 1.5; self.y = :bad; @x; end; end", "Cart.new.read", "Cart#read"],
  ["exception matcher", "class Cart; def read; @x = 1.5; begin; Missing; rescue (@x = :bad; NameError); end; @x; end; end", "Cart.new.read", "Cart#read"],
  ["exception target", "class Cart; def read; @x = /a/; begin; Missing; rescue NameError => @x; @x; end; end; end", "Cart.new.read", "Cart#read"],
  ["writer target", "class Cart; attr_writer :x; def read; @x = 1.5; self.x, y = :bad, 1; @x; end; end", "Cart.new.read", "Cart#read"],
  ["skipped assignment", "class Cart; attr_writer :x; def read(obj = nil); @x = (obj&.x = 1); @x; end; end", "Cart.new.read", "Cart#read"],
  ["skipped float setter", "class Cart; attr_writer :x; def read(obj = nil); obj&.x = 1.5; end; end", "Cart.new.read", "Cart#read"],
  ["namespace writes a field", "class Cart; N = 0; def read; @x = 1.5; (@x = Cart)::N; @x; end; end", "Cart.new.read", "Cart#read"]
].freeze
