# What a concern gives the class that includes it: its ClassMethods, by a
# module statement or a class_methods block, and what its included block
# runs there. Each case has another body that answers the same name.
AS = "require \"active_support/concern\"\nrequire \"active_support/core_ext/class/attribute\"\n"
LIM = "module Lim\n  extend ActiveSupport::Concern\n  class_methods do\n    def limit = 1\n  end\nend\n"
MOD = "module Lim\n  extend ActiveSupport::Concern\n  module ClassMethods\n    def limit = 1\n  end\nend\n"
TAG = "module Tag\n  extend ActiveSupport::Concern\n  module ClassMethods\n    def limit = 'a'\n  end\nend\n"
CASES = [
  ["a class_methods block", AS + LIM + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a ClassMethods module", AS + MOD + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["the class's own def", AS + MOD + "class Box\n  include Lim\n  def self.limit = 'a'\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a class below defines it", AS + MOD + "class Box\n  include Lim\n  def self.cap = limit\nend\nclass Small < Box\n  def self.limit = 'a'\nend\n", "Small.cap", "Box.cap"],
  ["two concerns, the later answers", AS + MOD + TAG + "class Box\n  include Lim\n  include Tag\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["two concerns, the other order", AS + MOD + TAG + "class Box\n  include Tag\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["two concerns in one include", AS + MOD + TAG + "class Box\n  include Tag, Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["an extend before the include", AS + TAG + "module Lim\n  def limit = 1\nend\nclass Box\n  extend Lim\n  include Tag\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["an extend after the include", AS + MOD + "module Tag\n  def limit = 'a'\nend\nclass Box\n  include Lim\n  extend Tag\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["an extend in the included block", AS + "module Tag\n  def limit = 'a'\nend\n" + MOD.sub("  module ClassMethods", "  included do\n    extend Tag\n  end\n  module ClassMethods") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["an include in the included block", AS + "module Tag\n  def limit = 'a'\nend\nmodule Lim\n  extend ActiveSupport::Concern\n  included do\n    include Tag\n  end\n  def limit = 1\nend\nclass Box\n  include Lim\n  def cap = limit\nend\n", "Box.new.cap", "Box#cap"],
  ["a def in the included block", AS + "module Lim\n  extend ActiveSupport::Concern\n  included do\n    def limit = 'a'\n  end\n  def limit = 1\nend\nclass Box\n  include Lim\n  def cap = limit\nend\n", "Box.new.cap", "Box#cap"],
  ["a singleton def in the included block", AS + MOD.sub("  module ClassMethods", "  included do\n    def self.limit = 'a'\n  end\n  module ClassMethods") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a class_attribute in the included block", AS + MOD.sub("  module ClassMethods", "  included do\n    class_attribute :limit, default: 'a'\n  end\n  module ClassMethods") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a class_attribute over the class's def", AS + "module Lim\n  extend ActiveSupport::Concern\n  included do\n    class_attribute :limit, default: 'a'\n  end\nend\nclass Box\n  def limit = 1\n  include Lim\n  def cap = limit\nend\n", "Box.new.cap", "Box#cap"],
  ["a class_attribute over a superclass's def", AS + "module Lim\n  extend ActiveSupport::Concern\n  included do\n    class_attribute :limit, default: 'a'\n  end\nend\nclass Base\n  def limit = 1\n  def cap = limit\nend\nclass Box < Base\n  include Lim\nend\n", "Box.new.cap", "Base#cap"],
  ["a concern of a concern", AS + TAG + "module Lim\n  extend ActiveSupport::Concern\n  include Tag\n  module ClassMethods\n    def limit = 1\n  end\nend\nclass Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a concern of a concern answers", AS + TAG + "module Lim\n  extend ActiveSupport::Concern\n  include Tag\nend\nclass Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["the included hook written as a def", AS + MOD.sub("  module ClassMethods", "  def self.included(base)\n    base.define_singleton_method(:limit) { 'a' }\n  end\n  module ClassMethods") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["append_features replaced", AS + "class Module\n  def limit = 'a'\nend\n" + MOD.sub("  module ClassMethods", "  def self.append_features(base) = nil\n  module ClassMethods") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["ClassMethods of a module that is no concern", AS + "class Module\n  def limit = 'a'\nend\n" + MOD.sub("  extend ActiveSupport::Concern\n", "") + "class Box\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a superclass has the concern first", AS + MOD + "class Base\n  include Lim\n  def self.limit = 'a'\nend\nclass Box < Base\n  include Lim\n  def self.cap = limit\nend\n", "Box.cap", "Box.cap"],
  ["a call of the class from outside", AS + MOD + "class Box\n  include Lim\nend\nclass Small < Box\n  def self.limit = 'a'\nend\nclass Setup\n  def self.cap = Box.limit\nend\n", "Setup.cap", "Setup.cap"],
  ["an extend on the class later", AS + MOD + "module Tag\n  def limit = 'a'\nend\nclass Box\n  include Lim\n  def self.cap = limit\nend\nclass Setup\n  def self.run = Box.extend(Tag)\nend\n", "Setup.run; Box.cap", "Box.cap"],
]
