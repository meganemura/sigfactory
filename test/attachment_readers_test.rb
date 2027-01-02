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
      model(dir, "Crate", "has_one_attached :lid\ndef lid = 1\n")
      model(dir, "Box", "has_one_attached :tape\n")
      model(dir, "GiftBox", "has_many_attached :tape\n", above: "Box")
      File.write(File.join(dir, "app/models/desk.rb"), "class Desk\n  def size = Parcel.new.label.byte_size\n  def wrong = Parcel.new.label.attach\nend\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      read = ->(name) { File.read(Dir[File.join(dir, "sig/sigfactory/**/#{name}.rbs")].first) }
      assert_includes read.("parcel"), "def label: #{ONE}"
      assert_includes read.("parcel"), "def photos: () -> untyped"
      refute_includes read.("crate"), ONE
      refute_includes read.("box"), ONE
      _, out = run_in(dir, "check")
      refute_match(/byte_size/, out)
      assert_match(%r{app/models/desk.rb:3}, out)

      model(dir, "Parcel", "has_one_attached :label\nhas_many_attached :photos\ndef forget = @active_storage_attached = { label: 1 }\n")
      status, out = run_in(dir, "rbs")
      assert_equal 0, status, out
      assert_includes read.("parcel"), "def label: () -> untyped"
    end
  end

  def test_a_late_macro_or_a_mention_of_the_kept_proxies_is_found
    late = ->(text) { Sigfactory::Redefined.late_attachment({ "a.rb" => text }) }
    assert_nil late.("class A\n  has_one_attached :x\nend\nmodule B\n  included do\n    has_many_attached :y\n  end\nend\n")
    ["class A\n  def self.f = has_many_attached(:x)\nend", "\nA.has_many_attached :x", "\nA.send(:has_many_attached, :x)",
     "\neval \"has_many_attached :x\"", "\n@active_storage_attached[:x] = 1"].each { assert_equal "a.rb:2", late.(_1), _1 }
    concern = { "a.rb" => "module B\n  included do\n    has_many_attached :y\n  end\nend\n" }
    assert_nil Sigfactory::Redefined.late_attachment(concern, ran: Set["a.rb"], mixed: Set["C"])
    assert_equal "a.rb:3", Sigfactory::Redefined.late_attachment(concern, ran: Set.new)
    assert_equal "a.rb:3", Sigfactory::Redefined.late_attachment(concern, mixed: Set["B"])
    assert_equal "a.rb:3", Sigfactory::Redefined.late_attachment(concern, mixed: nil)
  end
end
