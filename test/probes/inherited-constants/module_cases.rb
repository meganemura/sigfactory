# frozen_string_literal: true

# A module that Ruby finds through the ancestors of the class that includes
# it: its writes and methods are the class's too.
KEEPS = "module Keeps\n    def fill\n      @x = 's'\n      nil\n    end\n    def title = 's'\n  end"
SHELF = "class Shelf\n  #{KEEPS}\nend\n"
BODY = "\n  def set\n    @x = 1\n    nil\n  end\n  def got = @x\nend\n"
READ = "q = Q.new; q.set; q.fill; q.got"
CASES = [
  ["IC1 from the superclass", "#{SHELF}class Q < Shelf\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC2 from two classes above", "#{SHELF}class Box < Shelf; end\nclass Q < Box\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC3 from a mixin", "module Racks\n  #{KEEPS}\nend\nclass Q\n  include Racks\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC4 through a scope", "#{SHELF}class Box < Shelf; end\nclass Q\n  include Box::Keeps#{BODY}", READ, "Q#got"],
  ["IC5 beside a module of the same name at the top", "module Keeps; end\n#{SHELF}class Q < Shelf\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC6 the superclass itself", "class Shelf\n  class Row\n    def fill\n      @x = 's'\n      nil\n    end\n  end\nend\nclass Till < Shelf\n  class Q < Row#{BODY}end\n", "q = Till::Q.new; q.set; q.fill; q.got", "Till::Q#got"],
  ["IC7 prepended", "#{SHELF}class Q < Shelf\n  prepend Keeps#{BODY}", READ, "Q#got"],
  ["IC8 mixed in from outside", "#{SHELF}class Q < Shelf#{BODY}Q.include Shelf::Keeps\n", READ, "Q#got"],
  ["IC9 on the class", "#{SHELF}class Q < Shelf\n  extend Keeps\n  def self.set\n    @x = 1\n    nil\n  end\n  def self.got = @x\nend\n", "Q.set; Q.fill; Q.got", "Q.got"],
  ["IC10 in a block of the class", "#{SHELF}class Q < Shelf\n  class_eval { include Keeps }#{BODY}", READ, "Q#got"],
  ["IC11 opened a second time", "#{SHELF}class Q < Shelf; end\nclass Q\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC12 a method the module answers", "class Shelf\n  module Keeps\n    def title = 's'\n  end\nend\nclass Q < Shelf\n  prepend Keeps\n  def title = 1\n  def got = title\nend\n", "Q.new.got", "Q#got"],
  ["IC13 its own module first", "#{SHELF}class Q < Shelf\n  module Keeps\n    def fill\n      @x = :a\n      nil\n    end\n  end\n  include Keeps#{BODY}", READ, "Q#got"],
  ["IC14 in a singleton class", "#{SHELF}class Q < Shelf\n  class << self\n    include Keeps\n    def set\n      @x = 1\n      nil\n    end\n    def got = @x\n  end\nend\n", "Q.set; Q.fill; Q.got", "Q.got"],
  ["IC15 a constant that holds the module", "#{SHELF}class Q < Shelf\n  Kept = Keeps\n  include Kept#{BODY}", READ, "Q#got"],
].freeze
