# frozen_string_literal: true

require "test_helper"
require "sigfactory/workspace"
require "sigfactory/redefined"

# The reader that has_one_attached makes, in a copy of the shop.
class AttachmentReadersTest < Minitest::Test
  TABLES = <<~RUBY.gsub(/^(?=.)/, "  ")
    create_table "active_storage_attachments", force: :cascade do |t|
      t.string "name", null: false
      t.string "record_type", null: false
      t.bigint "record_id", null: false
      t.bigint "blob_id", null: false
      t.datetime "created_at", null: false
    end

    create_table "active_storage_blobs", force: :cascade do |t|
      t.string "key", null: false
      t.string "filename", null: false
      t.string "content_type"
      t.text "metadata"
      t.string "service_name", null: false
      t.bigint "byte_size", null: false
      t.string "checksum"
      t.datetime "created_at", null: false
    end

  RUBY
  ONE = "() -> ::ActiveStorage::Attached::One"

  def model(dir, name, code, above: "ApplicationRecord")
    table = above == "ApplicationRecord" ? %(  self.table_name = "orders"\n) : ""
    File.write(File.join(dir, "app/models/#{name.gsub(/(?<=.)([A-Z])/, '_\\1').downcase}.rb"), "class #{name} < #{above}\n#{table}#{code.gsub(/^(?=.)/, "  ")}end\n")
  end

  def run_in(dir, *command)
    status, out, err = Shop.sigfactory(dir, *command)
    [status, out + err]
  end

  def test_the_reader_gives_the_proxy_where_nothing_else_answers
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      application = File.join(dir, "config/application.rb")
      File.write(application, File.read(application).sub(%(require "action_cable/engine"\n), %(require "action_cable/engine"\nrequire "active_storage/engine"\n)))
      File.write(File.join(dir, "config/storage.yml"), "local:\n  service: Disk\n  root: tmp\n")
      schema = File.join(dir, "db/schema.rb")
      File.write(schema, File.read(schema).sub(%(  add_foreign_key "line_items", "orders"\n)) { TABLES + _1 })
      model(dir, "Parcel", "has_one_attached :label do |one|\n  one.variant :small, resize_to_limit: [10, 10]\nend\nhas_many_attached :photos\n")
      File.write(File.join(dir, "app/models/sealed.rb"), "module Sealed\n  extend ActiveSupport::Concern\n  included do\n    has_one_attached :seal\n  end\nend\n")
      model(dir, "Envelope", "include Sealed\n")
      model(dir, "Crate", "has_one_attached :lid\ndef lid = 1\n")
      model(dir, "Box", "has_one_attached :tape\n")
      model(dir, "GiftBox", "has_many_attached :tape\n", above: "Box")
      File.write(File.join(dir, "app/models/desk.rb"), "class Desk\n  def size = Parcel.new.label.byte_size\n  def wrong = Parcel.new.label.attach\nend\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      read = ->(name) { File.read(Dir[File.join(dir, "sig/sigfactory/**/#{name}.rbs")].first) }
      assert_includes read.("parcel"), "def label: #{ONE}"
      assert_includes read.("envelope"), "def seal: #{ONE}"
      assert_includes read.("parcel"), "def photos: () -> untyped"
      refute_includes read.("crate"), ONE
      refute_includes read.("box"), ONE
      _, out = run_in(dir, "check")
      refute_match(/byte_size/, out)
      assert_match(%r{app/models/desk.rb:3}, out)

      later = File.join(dir, "app/models/later.rb")
      File.write(later, "class Later\n  def self.go = Parcel.has_many :label, class_name: \"Order\", foreign_key: :customer_id\nend\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      assert_includes read.("parcel"), "def label: () -> untyped"
      assert_includes read.("envelope"), "def seal: #{ONE}"
      File.write(File.join(dir, "app/models/outer.rb"), "module Outer\n  extend ActiveSupport::Concern\n  include Sealed\nend\n")
      File.write(later, "class Later\n  def self.go = Parcel.include(Outer)\nend\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      assert_includes read.("envelope"), "def seal: () -> untyped"
      File.delete(later)

      model(dir, "Parcel", "has_one_attached :label\nhas_many_attached :photos\ndef forget = @active_storage_attached = { label: 1 }\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      assert_includes read.("parcel"), "def label: () -> untyped"
    end
  end

  def test_a_concern_brings_the_concerns_it_includes
    along = ->(text) { Sigfactory::Redefined.brought_along({ "a.rb" => text }, Set["A"]) }
    assert_equal Set["A", "B", "C"], along.("module B\n  include X::C\nend\nmodule A\n  include B\nend\nmodule D\n  include E\nend\n")
    assert_nil along.("module A\n  include pick\nend\n")
  end

  def test_only_a_macro_in_a_class_body_is_settled
    changes = ->(text) { Sigfactory::Redefined.attachment_changes({ "a.rb" => text }).map { [_1.line, _1.settled] } }
    assert_equal [[2, true], [6, false]], changes.("class A\n  has_one_attached :x\nend\nmodule B\n  included do\n    has_many_attached :y\n  end\nend\n")
    ["class A\n  def self.f = has_many_attached(:x)\nend", "\nA.has_many_attached :x", "\nA.send(:has_many_attached, :x)",
     "\neval \"has_many_attached :x\"", "\n@active_storage_attached[:x] = 1", "module B\n  has_many_attached :x\nend"].each { assert_equal [[2, false]], changes.(_1), _1 }
  end
end
