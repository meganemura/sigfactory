# frozen_string_literal: true

# A note that gives `me = self` the class of its def, in places where the
# local or the class may be another one. Cases for bin/probe.
OTHER = "class Other\n  def zed = 1\nend\n"
READ = "Other.new.instance_eval do\n    me\n  end"
CASES = [
  ["control", "#{OTHER}class Q\n  def get\n    me = self\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["control: the class, from below", "#{OTHER}class Q\n  def self.get\n    me = self\n    v = #{READ}\n    v\n  end\nend\nclass Low < Q\nend\n", "Low.get", "Q.get"],
  ["class << self", "#{OTHER}class Q\n  class << self\n    def get\n      me = self\n      v = #{READ}\n      v\n    end\n  end\nend\nclass Low < Q\nend\n", "Low.get", "Q.get"],
  ["written by the binding", "#{OTHER}class Q\n  def get\n    me = self\n    binding.local_variable_set(:me, 5)\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["written by the binding of a block", "#{OTHER}class Q\n  def get\n    me = self\n    proc { 1 }.binding.local_variable_set(:me, 5)\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["written by eval", "#{OTHER}class Q\n  def get\n    me = self\n    eval(\"me = 5\")\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a regexp's name", "#{OTHER}class Q\n  def get\n    me = self\n    /(?<me>a)/ =~ \"a\"\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a pattern's name", "#{OTHER}class Q\n  def get\n    me = self\n    5 => me\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a rescue's name", "#{OTHER}class Q\n  def get\n    me = self\n    raise \"a\" rescue 1\n    begin\n      raise \"b\"\n    rescue => me\n      1\n    end\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["the author's note on the def", "#{OTHER}class Q\n  def get # @type self: Other\n    me = self\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["the author's note on another type", "#{OTHER}class Q\n  def get # @type self: Integer\n    me = self\n    v = #{READ}\n    v\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a def in a def", "#{OTHER}class Q\n  def set\n    me = self\n    def self.get\n      me = 5\n      v = #{READ}\n      v\n    end\n    self\n  end\n  def get = set.get\nend\n", "Q.new.set.get", "Q#get"],
  ["a class made in a def", "#{OTHER}class Q\n  def get\n    kind = Class.new do\n      def give\n        me = self\n        v = #{READ}\n        v\n      end\n    end\n    kind.new.give\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a module's def", "#{OTHER}module M\n  def get\n    me = self\n    v = #{READ}\n    v\n  end\nend\nclass Q\n  include M\nend\n", "Q.new.get", "M#get"],
  ["a class in a module's name", "#{OTHER}module M\n  class Q\n    def get\n      me = self\n      v = #{READ}\n      v\n    end\n  end\nend\nclass Q\nend\n", "M::Q.new.get", "M::Q#get"],
].freeze
