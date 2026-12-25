# A hash given to self in one class, against an attribute writer of another. Each form is a shop of its own: z_q reads the attribute of a record that the call filled with an Integer.
box = "class Zbox < ApplicationRecord\n  self.table_name = \"customers\"\n  attr_accessor :ztop\n  def zset = self.ztop = \"a\"\nMORE\nend\n"
row = "JSON.parse('{\"ztop\": 7}').symbolize_keys"
plain = "class Zplain\n  attr_accessor :ztop\n  def initialize(ztop: nil) = @ztop = ztop\n  def self.zmake(row) = new(**row)\nend\n"
rec = ->(more, sup = "ApplicationRecord") { "class Zplain < #{sup}\n  self.table_name = \"customers\"\n#{more}\nend\n" }
form = lambda do |name, text, read, more = "", extra = {}|
  use = "class Zuse\n  def zrow = #{row}\n  def z_right = Zbox.new.tap { |b| b.zset }.ztop\n  def z_q = #{read}\nend\n"
  [name, { "app/models/zbox.rb" => box.sub("MORE", more), "app/models/zplain.rb" => text, "app/models/zuse.rb" => use }.merge(extra), "Zuse"]
end
[
  form.("right", plain, "Zplain.zmake(zrow).then { Zbox.new.tap { |b| b.zset }.ztop }"),
  form.("another name of the class", "Zplain = Zbox\nclass Zplain\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("a superclass by another name", "Zbase = Zbox\nclass Zplain < Zbase\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("a superclass that is made", "class Zplain < Class.new(Zbox)\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("new is that of the other", "class Zplain\n  define_singleton_method(:new, Zbox.method(:new))\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("create is that of the other", "class Zplain\n  define_singleton_method(:create!, &Zbox.method(:create!))\n  def self.zmake(row) = create!(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("update is that of an object", "class Zplain\n  def initialize(box) = define_singleton_method(:assign_attributes, box.method(:assign_attributes))\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("build of an association", rec.("  has_one :zbox, foreign_key: :id\n  def zfill(row) = build_zbox(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("create of an association", rec.("  has_one :zbox, foreign_key: :id\n  def zfill(row) = create_zbox(row)"), "Zplain.first.zfill(zrow).ztop"),
  form.("delegate", "class Zplain\n  attr_reader :zbox\n  delegate :assign_attributes, to: :zbox\n  def initialize(zbox) = @zbox = zbox\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("delegate_missing_to", "class Zplain\n  attr_reader :zbox\n  delegate_missing_to :zbox\n  def initialize(zbox) = @zbox = zbox\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("a delegator", "class Zplain < SimpleDelegator\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("a delegate class", "class Zplain < DelegateClass(Zbox)\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("def_delegators", "class Zplain\n  extend Forwardable\n  def_delegators :@zbox, :assign_attributes\n  def initialize(zbox) = @zbox = zbox\n  def zfill(row) = assign_attributes(row)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("method_missing", "class Zplain\n  def initialize(zbox) = @zbox = zbox\n  def zfill(row) = assign_attributes(row)\n  def respond_to_missing?(*) = true\n  def method_missing(name, ...) = @zbox.public_send(name, ...)\nend\n", "Zbox.new.tap { |b| Zplain.new(b).zfill(zrow) }.ztop"),
  form.("method_missing of the class", "class Zplain\n  def self.zmake(row) = create!(row)\n  def self.respond_to_missing?(*) = true\n  def self.method_missing(name, ...) = Zbox.public_send(name, ...)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("a prepended new", "class Zplain\n  singleton_class.prepend(Module.new { define_method(:new, &Zbox.method(:new)) })\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("a writer of a module", rec.("  include Zmix\n  def self.zmake(row) = new(**row)"), "Zplain.zmake(zrow).zmid", "  include Zmix", { "app/models/zmix.rb" => "module Zmix\n  attr_accessor :zmid\n  def zmid_set = self.zmid = \"a\"\nend\n" }),
  form.("a class above fills", "class Zplain < ApplicationRecord\n  self.abstract_class = true\n  def self.zmake(row) = new(**row)\nend\n", "Zlow.zmake(zrow).zlo", "", { "app/models/zlow.rb" => "class Zlow < Zplain\n  self.table_name = \"customers\"\n  attr_accessor :zlo\n  def zlo_set = self.zlo = \"a\"\nend\n" }),
  form.("a class below made while it runs", "class Zplain < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.zmake(row) = new(**row)\nend\n", "Class.new(Zplain) { def self.name = \"Zk\"; include Zmix }.zmake({ zmid: 7 }.to_h).zmid", "  include Zmix", { "app/models/zmix.rb" => "module Zmix\n  attr_accessor :zmid\n  def zmid_set = self.zmid = \"a\"\nend\n" }),
  form.("a module put in later", "class Zplain < ApplicationRecord\n  self.table_name = \"customers\"\n  def self.zmake(row) = new(**row)\nend\n", "Zplain.include(Zmix) && Zplain.zmake({ \"zmid\" => 7 }.symbolize_keys).zmid", "  include Zmix", { "app/models/zmix.rb" => "module Zmix\n  attr_accessor :zmid\n  def zmid_set = self.zmid = \"a\"\nend\n" }),
  form.("the class of a scope", rec.("  has_many :zboxes, foreign_key: :id\n  def zfill(row) = zboxes.build(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("an alias of build", rec.("  has_one :zbox, foreign_key: :id\n  alias create build_zbox\n  def zfill(row) = create(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("an alias of new", "class Zplain\n  class << self\n    attr_accessor :zother\n    delegate :new, to: :zother\n    def zmake(row) = new(**row)\n  end\n  self.zother = Zbox\nend\n", "Zplain.zmake(zrow).ztop"),
  form.("attributes of an association on self", rec.("  belongs_to :zbox, foreign_key: :id, optional: true\n  accepts_nested_attributes_for :zbox\n  def zfill(row) = assign_attributes(row)"), "Zplain.new.tap { |p| p.zfill(JSON.parse('{\"zbox_attributes\": {\"ztop\": 7}}')) }.zbox.ztop"),
  form.("a nested class of the same last name", "class Zplain\n  class Zbox\n    def self.zmake(row) = new(**row)\n    def self.new(**row) = ::Zbox.allocate.tap { |b| b.send(:initialize, row) }\n  end\nend\n", "Zplain::Zbox.zmake(zrow).ztop"),
  form.("build with a literal row", rec.("  has_one :zbox, foreign_key: :id\n  def zfill = build_zbox(ztop: 7)"), "Zplain.new.zfill.ztop"),
  form.("build with a parsed row", rec.("  has_one :zbox, foreign_key: :id\n  def zfill = build_zbox(JSON.parse(%({\"ztop\": 7})))"), "Zplain.new.zfill.ztop"),
  form.("has_many build", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = zboxes.build(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("has_many new", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = zboxes.new(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("first_or_initialize", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = Zbox.where(id: 0).first_or_initialize(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("build in a block", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = [row].map { |one| build_zbox(one) }.first"), "Zplain.new.zfill(zrow).ztop"),
  form.("build on another", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = Zplain.new.build_zbox(row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("try", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = try(:build_zbox, row)"), "Zplain.new.zfill(zrow).ztop"),
  form.("update of the one", rec.("  has_one :zbox, foreign_key: :id\n  has_many :zboxes, class_name: \"Zbox\", foreign_key: :id\n  def zfill(row) = build_zbox.tap { |z| z.assign_attributes(row) }"), "Zplain.new.zfill(zrow).ztop"),
]
