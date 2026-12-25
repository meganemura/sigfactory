# frozen_string_literal: true

# A method of a class hands a hash of unknown keys to `new`, `update`, or the like on self. The rule takes that hash for one that
# fills an object of that class alone. Each text makes the hash fill a Box all the same, whose writer is `size=`.
# "held" is right in all but the ones named `right`.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby texts.rb CHECKOUT
checkout = ARGV.fetch(0)
$LOAD_PATH.unshift("#{checkout}/lib")
require "sigfactory"
require "sigfactory/cli"

BASE = "class ApplicationRecord < ActiveRecord::Base; end\nclass Box < ApplicationRecord\n  attr_accessor :size\nend\n"
MAKE = "def self.make(row) = new(row)"
FILL = "def fill(row) = assign_attributes(row)"
# name => [text, the classes that are a Box]
TEXTS = {
  "right" => "class Desk\n  #{MAKE}\nend",
  "right, a record" => "class Desk < ApplicationRecord\n  #{FILL}\nend",
  "a class below" => ["class Desk < Box\n  #{MAKE}\nend", %w[Box Desk]],
  "new of the class above it" => "class Base\n  def self.new(...) = Box.public_send(:new, ...)\nend\nclass Desk < Base\n  #{MAKE}\nend",
  "new of the class above it, delegated" => "class Base\n  class << self\n    delegate :new, to: :Box\n  end\nend\nclass Desk < Base\n  #{MAKE}\nend",
  "new of a module" => "module Makes\n  delegate :new, to: :Box\nend\nclass Desk\n  extend Makes\n  #{MAKE}\nend",
  "new of a module, put on elsewhere" => "module Makes\n  delegate :new, to: :Box\nend\nclass Desk\n  #{MAKE}\nend\nDesk.extend(Makes)",
  "new of a module put ahead" => "module Makes\n  delegate :new, to: :Box\nend\nclass Desk\n  #{MAKE}\nend\nDesk.singleton_class.prepend(Makes)",
  "new, an alias of make_box" => "class Desk\n  class << self\n    def box(...) = Box.allocate.tap { _1.send(:initialize, ...) }\n    alias new box\n  end\n  #{MAKE}\nend",
  "delegate" => "class Desk\n  delegate :assign_attributes, to: :box\n  def box = Box.last\n  #{FILL}\nend",
  "delegate in the class above" => "class Base\n  delegate :assign_attributes, to: :box\n  def box = Box.last\nend\nclass Desk < Base\n  #{FILL}\nend",
  "delegate in a module" => "module Boxed\n  delegate :assign_attributes, to: :box\n  def box = Box.last\nend\nclass Desk\n  include Boxed\n  #{FILL}\nend",
  "delegate missing" => "class Desk\n  delegate_missing_to :box\n  def box = Box.last\n  #{FILL}\nend",
  "delegate missing in the class above" => "class Base\n  delegate_missing_to :box\n  def box = Box.last\nend\nclass Desk < Base\n  #{FILL}\nend",
  "def_delegators" => "class Desk\n  extend Forwardable\n  def_delegators :box, :assign_attributes\n  def box = Box.last\n  #{FILL}\nend",
  "def_delegator with a name" => "class Desk\n  extend Forwardable\n  def_delegator :box, :assign_attributes, :update\n  def box = Box.last\n  def fill(row) = update(row)\nend",
  "instance_delegate" => "class Desk\n  extend Forwardable\n  instance_delegate %i[assign_attributes] => :box\n  def box = Box.last\n  #{FILL}\nend",
  "method_missing" => "class Desk\n  def box = Box.last\n  def method_missing(name, ...) = box.public_send(name, ...)\n  def respond_to_missing?(*) = true\n  #{FILL}\nend",
  "method_missing of the class" => "class Desk\n  def self.method_missing(name, ...) = Box.public_send(name, ...)\n  def self.make(row) = create(row)\nend",
  "SimpleDelegator" => "class Desk < SimpleDelegator\n  #{FILL}\nend",
  "SimpleDelegator above" => "class Base < SimpleDelegator\nend\nclass Desk < Base\n  #{FILL}\nend",
  "DelegateClass" => "class Desk < DelegateClass(Box)\n  #{FILL}\nend",
  "Draper" => "class Desk < Draper::Decorator\n  delegate_all\n  #{FILL}\nend",
  "extension of an association" => "class Shop < ApplicationRecord\n  has_many :boxes do\n    def fill(row) = create(row)\n  end\nend",
  "extension of an association, a module" => "class Shop < ApplicationRecord\n  has_many :boxes, -> { extending(Fills) }\nend\nmodule Fills\n  def fill(row) = create(row)\nend",
  "extending with a block" => "class Shop < ApplicationRecord\n  def all_boxes\n    Box.all.extending do\n      def fill(row) = create(row)\n    end\n  end\nend",
  "extending in a class of its own" => "class Shop\n  class Fills < Module\n    def fill(row) = create(row)\n  end\nend",
  "class_eval" => "class Desk\n  Box.class_eval do\n    #{MAKE}\n  end\nend",
  "class_eval in a def" => "class Desk\n  def self.go = Box.class_eval { def self.make(row) = new(row) }\nend",
  "instance_eval in a def" => "class Desk\n  def go(row) = Box.last.instance_eval { assign_attributes(row) }\nend",
  "instance_exec, a named block" => "class Desk\n  def go(row)\n    work = proc { assign_attributes(row) }\n    Box.last.instance_exec(&work)\n  end\nend",
  "tap" => "class Desk\n  def go(row) = Box.last.tap { |_| self.assign_attributes(row) }\nend",
  "a def in a def of an eval" => "class Desk\n  def self.go = Box.instance_eval { def make(row) = new(row) }\nend",
  "a def on a value" => "class Desk\n  def go(row)\n    box = Box.last\n    def box.fill(row) = assign_attributes(row)\n    box.fill(row)\n  end\nend",
  "class << a value" => "class Desk\n  def go(row)\n    box = Box.last\n    class << box\n      def fill(row) = assign_attributes(row)\n    end\n    box.fill(row)\n  end\nend",
  "class << a constant in it" => "class Desk\n  KEPT = Box\n  class << KEPT\n    def make(row) = new(row)\n  end\nend",
  "class << self in an eval" => "class Desk\n  Box.instance_eval do\n    class << self\n      def make(row) = new(row)\n    end\n  end\nend",
  "a class by another name" => ["class Desk\nend\nKept = Box\nclass Kept\n  #{MAKE}\nend", %w[Box]],
  "above by another name" => ["Kept = Box\nclass Desk < Kept\n  #{MAKE}\nend", %w[Box Desk]],
  "above by a call" => ["class Desk < Class.new(Box)\n  #{MAKE}\nend", %w[Box Desk]],
  "above by a word" => ["class Desk < \"Box\".constantize\n  #{MAKE}\nend", %w[Box Desk]],
  "Struct.new with a block" => "class Shop\n  Desk = Struct.new(:one) do\n    def fill(row) = one.then { assign_attributes(row) }\n  end\nend",
  "instance_method bound" => "class Desk < ApplicationRecord\n  module Fills\n    #{FILL}\n  end\nend\nDesk::Fills.instance_method(:fill).bind_call(Box.last, {})",
  "a module in a class" => "class Desk\n  module Fills\n    #{FILL}\n  end\nend\nBox.include(Desk::Fills)",
  "a module, class_methods" => "module Fills\n  extend ActiveSupport::Concern\n  class_methods do\n    def make(row) = new(row)\n  end\nend\nclass Box\n  include Fills\nend",
  "concerning in a class" => "class Desk\n  Box.concerning(:Fills) do\n    #{FILL}\n  end\nend",
  "on_load in a class" => "class Desk\n  ActiveSupport.on_load(:active_record) do\n    #{FILL}\n  end\nend",
  "allocate and send" => "class Desk\n  def self.new(*) = Box.new\n  def self.make(row) = new(row)\nend",
  "becomes" => "class Desk < ApplicationRecord\n  def as_box(row) = becomes(Box).then { assign_attributes(row) }\nend",
  "nested attributes" => "class Desk < ApplicationRecord\n  has_one :box\n  accepts_nested_attributes_for :box\n  #{FILL}\nend",
  "nested attributes above" => "class Base < ApplicationRecord\n  has_one :box\n  accepts_nested_attributes_for :box\nend\nclass Desk < Base\n  #{FILL}\nend",
  "nested by a module" => "module Nests\n  def self.included(on) = on.accepts_nested_attributes_for(:box)\nend\nclass Desk < ApplicationRecord\n  has_one :box\n  include Nests\n  #{FILL}\nend",
  "a writer that hands it on" => "class Desk < ApplicationRecord\n  def box=(row)\n    Box.last.attributes = row\n  end\n  #{FILL}\nend",
  "a writer by delegate" => "class Desk < ApplicationRecord\n  has_one :box\n  delegate :attributes=, to: :box, prefix: true\n  #{FILL}\nend",
  "a writer of the size, delegated" => "class Desk < ApplicationRecord\n  has_one :box\n  delegate :size=, to: :box\n  #{FILL}\nend",
  "a writer of the size, delegated, all" => "class Desk < ApplicationRecord\n  has_one :box\n  delegate(*%w[size].map { \"\#{_1}=\" }, to: :box)\n  #{FILL}\nend",
  "a writer of the size by delegate_missing" => "class Desk\n  include ActiveModel::AttributeAssignment\n  delegate_missing_to :box\n  def box = Box.last\n  #{FILL}\nend",
  "a writer of the size by method_missing" => "class Desk\n  include ActiveModel::AttributeAssignment\n  def box = Box.last\n  def method_missing(name, ...) = box.public_send(name, ...)\n  def respond_to_missing?(*) = true\n  #{FILL}\nend",
  "initialize hands it on" => "class Desk\n  def initialize(row)\n    @box = Box.last\n    @box.attributes = row\n  end\n  #{MAKE}\nend",
  "initialize by super" => "class Base\n  def initialize(row) = row.each { |name, value| Box.last.public_send(\"\#{name}=\", value) }\nend\nclass Desk < Base\n  #{MAKE}\nend",
  "refine" => "module Fills\n  refine(Box) do\n    #{FILL}\n  end\nend",
  "define_method" => "class Desk\n  Box.define_method(:fill) { |row| assign_attributes(row) }\nend",
  "BEGIN of a rake file" => "def make(row) = new(row)\nBox.extend(self)",
  "a def in class Object" => "class Object\n  def fill(row) = assign_attributes(row)\nend",
  "a def in BasicObject" => "class BasicObject\n  def fill(row) = assign_attributes(row)\nend",
  "a def in ActiveRecord::Base" => "class ActiveRecord::Base\n  def fill(row) = assign_attributes(row)\nend",
  "a def in ActiveRecord::Base, nested" => "module ActiveRecord\n  class Base\n    def fill(row) = assign_attributes(row)\n  end\nend",
  "a def in ActiveRecord::Relation" => "class ActiveRecord::Relation\n  def make(row) = create(row)\nend",
  "a def in CollectionProxy" => "module ActiveRecord\n  module Associations\n    class CollectionProxy\n      def make(row) = create(row)\n    end\n  end\nend",
  "a def in Class" => "class Class\n  def make(row) = new(row)\nend",
  "a def in Module" => "class Module\n  def make(row) = new(row)\nend",
  "a def in the relation of the class" => "class Box::ActiveRecord_Relation\n  def make(row) = create(row)\nend",
  "a def in a class of Rails above a relation" => "class ActiveRecord::Associations::CollectionAssociation\n  def make(row) = build(row)\nend",
  "a def in HasOneAssociation" => "class ActiveRecord::Associations::HasOneAssociation\n  def make(row) = build(row)\nend",
  "a record of the parent table, instantiate" => "class Desk < ApplicationRecord\n  self.table_name = \"boxes\"\n  def self.discriminate_class_for_record(*) = Box\n  #{MAKE}\nend",
  "single table, new gives a class below" => ["class Thing < ApplicationRecord\n  #{MAKE}\nend\nclass Box < Thing\nend", %w[Box]],
  "single table, inheritance_column" => ["class Thing < ApplicationRecord\n  self.inheritance_column = \"kind\"\n  def self.sti_name = \"thing\"\n  def self.find_sti_class(name) = Box\n  #{MAKE}\nend", %w[Box]]
}.freeze
rule = Sigfactory::KeyedWriters
above = %w[ActiveRecord::Base ActiveRecord::AttributeAssignment Object]
held = 0
TEXTS.each do |name, (text, family)|
  method = Sigfactory::Parameters::Method.new(owner: "::Box", name: "size=", parameters: [], callers: [], open: nil, forwarders: [], above: [], unfollowed: {})
  texts = { "base.rb" => BASE, "a.rb" => text }
  why = rule.new(texts, mixed: Set.new, answers: {}).opened([method], [], { ["::Box", "size="] => [above, family || ["Box"]] }).first.open
  right = name.start_with?("right")
  held += 1 if why && !right
  puts "TAKEN #{name}" if why.nil? && !right
  puts "control #{name}: #{why || "taken"}" if right
end
puts "#{held} held"
