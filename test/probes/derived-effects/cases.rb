# frozen_string_literal: true

CASES = [
  ["skipped assignment", "class Cart; attr_writer :x; def read(obj = nil); @x = (obj&.x = 1); @x; end; end", "Cart.new.read", "Cart#read"],
  ["skipped float setter", "class Cart; attr_writer :x; def read(obj = nil); obj&.x = 1.5; end; end", "Cart.new.read", "Cart#read"],
  ["namespace writes a field", "class Cart; N = 0; def read; @x = 1.5; (@x = Cart)::N; @x; end; end", "Cart.new.read", "Cart#read"]
].freeze
