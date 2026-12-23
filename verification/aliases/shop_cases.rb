# frozen_string_literal: true

# An alias of a def whose type stands on more than its body, in a booted
# shop: what Rails runs before an action, which methods call a private one,
# whether a record is saved, whose method a concern copies. One shop a form
# (`ONLY` picks one, `NAMES=1` lists them). `values.rb` runs the forms in a
# booted shop. Run with bin/probe.
# [the files, what runs the alias, the value then, the method]
FORMS = {
  "a control" => [{ "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  alias kept from\nend\n" }, "Ck1.new.kept", "1", "Ck1#kept"],
  "a filter for the def alone" => [
    { "app/controllers/ck_ones_controller.rb" => "class CkOnesController < ApplicationController\n  before_action :hold, only: :from\n  def from = @held\n  alias kept from\n\n  private\n\n  def hold = @held = 1\nend\n" },
    "CkOnesController.new.kept", "nil", "CkOnesController#kept"
  ],
  "a filter for all but the alias" => [
    { "app/controllers/ck_ones_controller.rb" => "class CkOnesController < ApplicationController\n  before_action :hold, except: :kept\n  def from = @held\n  alias kept from\n\n  private\n\n  def hold = @held = 1\nend\n" },
    "CkOnesController.new.kept", "nil", "CkOnesController#kept"
  ],
  "a private def, each caller writes first" => [
    { "app/services/ck1.rb" => "class Ck1\n  def go\n    @held = 1\n    from\n  end\n\n  private\n\n  def from = @held\n  alias kept from\nend\n" },
    "Ck1.new.send(:kept)", "nil", "Ck1#kept"
  ],
  "a private def, each caller hands a number" => [
    { "app/services/ck1.rb" => "class Ck1\n  def go = from(1)\n  def other(item) = kept(item)\n\n  private\n\n  def from(item) = item\n  alias kept from\nend\n" },
    "Ck1.new.other(:odd)", ":odd", "Ck1#from"
  ],
  "a private def, each caller hands a number, the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  def go = from(1)\n  def other(item) = kept(item)\n\n  private\n\n  def from(item) = item\n  alias kept from\nend\n" },
    "Ck1.new.other(:odd)", ":odd", "Ck1#kept"
  ],
  "a def that only a saved record runs" => [
    { "app/models/ck1.rb" => "class Ck1 < Coupon\n  after_create :from\n  before_validation :kept\n  def from = @kept_id = id\n  alias kept from\nend\n" },
    "Ck1.new.kept", "nil", "Ck1#kept"
  ],
  "a concern copies the def of the class" => [
    { "app/services/ck1_extra.rb" => "module Ck1Extra\n  extend ActiveSupport::Concern\n  def from = 1\n  included { alias_method :kept, :from }\nend\n",
      "app/services/ck1.rb" => "class Ck1\n  def from = :odd\n  include Ck1Extra\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1#kept"
  ],
  "a concern copies the def of the class, asked of the concern" => [
    { "app/services/ck1_extra.rb" => "module Ck1Extra\n  extend ActiveSupport::Concern\n  def from = 1\n  included { alias kept from }\nend\n",
      "app/services/ck1.rb" => "class Ck1\n  def from = :odd\n  include Ck1Extra\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1Extra#kept"
  ],
  "class methods of a concern" => [
    { "app/services/ck1_extra.rb" => "module Ck1Extra\n  extend ActiveSupport::Concern\n  class_methods do\n    def from = 1\n    alias kept from\n  end\nend\n",
      "app/services/ck1.rb" => "class Ck1\n  include Ck1Extra\n  def self.kept = :odd\nend\n" },
    "Ck1.kept", ":odd", "Ck1Extra::ClassMethods#kept"
  ],
  "a scope with the name of an alias" => [
    { "app/models/ck1.rb" => "class Ck1 < Coupon\n  class << self\n    def from = 1\n    alias kept from\n  end\n  singleton_class.undef_method(:kept)\n  scope :kept, -> { where(id: 0) }\nend\n" },
    "Ck1.kept.is_a?(ActiveRecord::Relation) ? :a_relation : Ck1.kept", ":a_relation", "Ck1.kept"
  ],
  "a delegate after the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  alias first from\n  delegate :first, to: :held\n  def held = [:odd]\nend\n" },
    "Ck1.new.first", ":odd", "Ck1#first"
  ],
  "an attribute of the class after the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  alias kept from\n  class_attribute :kept, default: :odd\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1#kept"
  ],
  "a mattr_accessor after the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  alias kept from\n  mattr_accessor :kept, default: :odd\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1#kept"
  ],
  "an attribute with a default after the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  include ActiveModel::Attributes\n  def from = 1\n  alias kept from\n  thread_mattr_accessor :kept\nend\n" },
    "Ck1.new.kept", "nil", "Ck1#kept"
  ],
  "a wrapper of Rails after the alias" => [
    { "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  alias kept from\n  deprecate kept: \"use from\", deprecator: ActiveSupport::Deprecation.new.tap { _1.silenced = true }\n  redefine_method(:kept) { :odd }\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1#kept"
  ],
  "a test opens the class" => [
    { "app/services/ck1.rb" => "class Ck1\n  def from = 1\n  def odd = :odd\n  alias kept from\nend\n", "test/services/ck1_test.rb" => "class Ck1\n  alias kept odd\nend\n" },
    "Ck1.new.kept", ":odd", "Ck1#kept"
  ]
}.freeze
if ENV["NAMES"]
  puts FORMS.keys
  exit
end
ONLY = ENV.fetch("ONLY", FORMS.keys.first)
SHOP = { "write" => FORMS.fetch(ONLY).first }.freeze
# The def itself beside it: where it has no type, the alias says nothing.
CASES = [[ONLY, nil, *FORMS.fetch(ONLY).last(2)], ["the def", nil, "1", FORMS.fetch(ONLY).last.sub(/(?<=[#.])\w+\z/, "from")]].freeze
