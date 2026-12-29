# frozen_string_literal: true

CASES = [
  ["writer alias", "class Cart; attr_writer :x; alias y= x=; def read; @x = 1.5; self.y = :bad; @x; end; end", "Cart.new.read", "Cart#read"],
  ["writer method alias", "class Cart; attr_writer :x; alias_method :y=, :x=; def read; @x = 1.5; self.y = :bad; @x; end; end", "Cart.new.read", "Cart#read"],
  ["exception matcher", "class Cart; def read; @x = 1.5; begin; Missing; rescue (@x = :bad; NameError); end; @x; end; end", "Cart.new.read", "Cart#read"],
  ["exception target", "class Cart; def read; @x = /a/; begin; Missing; rescue NameError => @x; @x; end; end; end", "Cart.new.read", "Cart#read"],
  ["writer target", "class Cart; attr_writer :x; def read; @x = 1.5; self.x, y = :bad, 1; @x; end; end", "Cart.new.read", "Cart#read"],
  ["skipped assignment", "class Cart; attr_writer :x; def read(obj = nil); @x = (obj&.x = 1); @x; end; end", "Cart.new.read", "Cart#read"],
  ["skipped float setter", "class Cart; attr_writer :x; def read(obj = nil); obj&.x = 1.5; end; end", "Cart.new.read", "Cart#read"],
  ["namespace writes a field", "class Cart; N = 0; def read; @x = 1.5; (@x = Cart)::N; @x; end; end", "Cart.new.read", "Cart#read"]
].freeze
