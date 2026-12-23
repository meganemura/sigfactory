# Attributes that Active Support and singleton classes make with no def, and
# aliases of methods the text does not show: each writes or replaces what a
# typed method reads.
AS = "require \"active_support/core_ext/class/attribute\"\n"
CASES = [
  ["class_attribute writer writes the ivar", AS + "class Box\n  class_attribute :limit\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute after a def", AS + "class Box\n  def limit = 1\n  class_attribute :limit, default: 'a'\n  def cap = limit\nend\n", "Box.new.cap", "Box#cap"],
  ["class_attribute below", AS + "class Box\n  def limit = 1\n  def cap = limit\nend\nclass Small < Box\n  class_attribute :limit, default: 'a'\nend\n", "Small.new.cap", "Box#cap"],
  ["alias of an inherited method over a def", "class Base\n  def name = 'a'\nend\nclass Box < Base\n  def label = 1\n  alias label name\n  def cap = label\nend\n", "Box.new.cap", "Box#cap"],
  ["alias of an inherited method below", "class Box\n  def name = 'a'\n  def label = 1\n  def cap = label\nend\nclass Small < Box\n  alias label name\nend\n", "Small.new.cap", "Box#cap"],
  ["singleton_class.attr_accessor over a def", "class Box\n  def self.label = 1\n  singleton_class.attr_accessor :label\n  def self.cap = label\nend\n", "Box.label = 'a'; Box.cap", "Box.cap"],
  ["singleton_class.attr_accessor writes the ivar", "class Box\n  @label = 1\n  singleton_class.attr_accessor :label\n  def self.cap = @label\nend\n", "Box.label = 'a'; Box.cap", "Box.cap"],
  ["singleton_class.alias_method over a def", "class Box\n  def self.label = 1\n  def self.name = 'a'\n  singleton_class.alias_method :label, :name\n  def self.cap = label\nend\n", "Box.cap", "Box.cap"],
  ["private alias of an unread private method", "class Base\n  private\n  def name = 'a'\nend\nclass Box < Base\n  alias label name\n  def cap = label\nend\n", "Box.new.cap", "Box#cap"],
  ["class_attribute with options the text does not settle", AS + "class Box\n  class_attribute :limit, **{ default: 2 }\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute of a superclass", AS + "class Base\n  class_attribute :limit\nend\nclass Box < Base\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute in a singleton class", AS + "class Box\n  class << self\n    class_attribute :limit\n  end\n  @limit = 1\n  def self.cap = @limit\nend\n", "Box.limit = 'a'; Box.cap", "Box.cap"],
  ["class_attribute in included", "require \"active_support/concern\"\n" + AS + "module Lim\n  extend ActiveSupport::Concern\n  included do\n    class_attribute :limit\n  end\nend\nclass Box\n  include Lim\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["attr_accessor in included", "require \"active_support/concern\"\nmodule Lim\n  extend ActiveSupport::Concern\n  included do\n    attr_accessor :limit\n  end\nend\nclass Box\n  include Lim\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute with a reader's own variable", AS + "class Box\n  class_attribute :limit, default: 1\n  def initialize\n    @limit = 1\n  end\n  def cap = limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute with no instance writer", AS + "class Box\n  class_attribute :limit, instance_writer: false\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\n", "Box.new.cap", "Box#cap"],
  ["class_attribute on another class", AS + "class Box\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\nclass Setup\n  def self.run = Box.class_attribute(:limit)\nend\n", "Setup.run; b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["class_attribute by a send", AS + "class Box\n  def initialize\n    @limit = 1\n  end\n  def cap = @limit\nend\nclass Setup\n  def self.run = Box.send(:class_attribute, :limit, default: nil)\nend\n", "Setup.run; b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
  ["attr_internal writes a variable of another name", "require \"active_support/core_ext/module/attr_internal\"\nclass Box\n  attr_internal :limit\n  def initialize\n    @_limit = 1\n  end\n  def cap = @_limit\nend\n", "b = Box.new; b.limit = 'a'; b.cap", "Box#cap"],
]
