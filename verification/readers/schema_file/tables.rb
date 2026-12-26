# frozen_string_literal: true

# One table per kind of definition a schema file holds, for compare.rb.
# Each adapter's own types stand in a table of their own.
postgresql = ENV["SCHEMA_FILE_ADAPTER"] == "postgresql"
ActiveRecord::Schema[8.1].define(version: 1) do
  if postgresql
    enable_extension "citext"
    enable_extension "hstore"
    enable_extension "ltree"
    create_enum "mood", ["sad", "it's fine"]
  end

  create_table "authors", force: :cascade do |t|
    t.string "name", null: false
    t.string "short", limit: 20, default: "it's"
    t.string "blank", default: "", null: false
    t.text "bio", default: "two\nlines"
    t.integer "age", default: 0, null: false
    t.integer "small", limit: 2
    t.integer "wide", limit: 8, default: -5
    t.bigint "count"
    t.float "score", default: 1.5
    t.float "narrow", limit: 24
    t.decimal "price", precision: 8, scale: 2, default: "0.0"
    t.decimal "whole", precision: 8
    t.decimal "zero", precision: 8, scale: 0
    t.decimal "any"
    t.boolean "admin", default: false, null: false
    t.boolean "active", default: true
    t.date "born_on"
    t.date "since", default: "2020-01-02"
    t.time "wakes_at"
    t.time "sleeps_at", precision: 3
    t.datetime "seen_at"
    t.datetime "exact_at", precision: 3
    t.datetime "loose_at", precision: nil
    t.datetime "made_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.binary "avatar"
    t.json "settings", default: {}
    t.virtual "loud", type: :string, as: "upper(name)", stored: true
    t.string "sorted", collation: (postgresql ? "C" : "NOCASE")
    t.timestamps
  end

  create_table "books", force: :cascade do |t|
    t.references "author", null: false, foreign_key: true
    t.belongs_to "editor", foreign_key: { to_table: :authors }
    t.references "subject", polymorphic: true
    t.bigint "second_id"
    t.index ["author_id"], name: "by_author"
  end
  add_foreign_key "books", "authors", column: "second_id", on_delete: :cascade

  create_table "words", id: :string, force: :cascade do |t|
    t.text "body"
  end
  create_table "small_keys", id: :integer, force: :cascade do |t|
    t.text "body"
  end
  create_table "slugs", primary_key: "slug", id: :string, force: :cascade do |t|
    t.text "body"
  end
  create_table "joins", id: false, force: :cascade do |t|
    t.integer "left_id", null: false
    t.integer "right_id"
  end
  create_table "pairs", primary_key: ["a", "b"], force: :cascade do |t|
    t.integer "a", null: false
    t.integer "b", null: false
  end

  if postgresql
    create_table "tokens", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
      t.uuid "other", default: -> { "gen_random_uuid()" }
      t.jsonb "data", default: {}, null: false
      t.jsonb "list", default: []
      t.string "tags", default: [], array: true
      t.string "kinds", default: ["a", "b c"], array: true
      t.integer "numbers", array: true
      t.bigint "wide_numbers", default: [1, 2], array: true
      t.decimal "prices", precision: 6, scale: 2, array: true
      t.datetime "times", array: true
      t.enum "mood", default: "sad", enum_type: "mood"
      t.enum "moods", array: true, enum_type: "mood"
      t.citext "email"
      t.hstore "pairs", default: {}
      t.ltree "path"
      t.inet "address"
      t.cidr "network"
      t.macaddr "card"
      t.xml "document"
      t.tsvector "search"
      t.bit "flags", limit: 8
      t.bit "flag"
      t.bit_varying "more", limit: 5
      t.bit_varying "most"
      t.money "cost"
      t.interval "wait"
      t.interval "exact", precision: 3
      t.oid "blob"
      t.point "spot"
      t.line "line"
      t.lseg "lseg"
      t.box "box"
      t.path "way"
      t.polygon "polygon"
      t.circle "circle"
      t.box "boxes", array: true
      t.daterange "days"
      t.numrange "range"
      t.tsrange "span"
      t.tstzrange "zoned"
      t.int4range "small_range"
      t.int8range "large_range"
      t.timestamptz "at"
      t.timestamptz "at_exact", precision: 3
    end
    create_table "old_keys", id: :serial, force: :cascade do |t|
      t.serial "number", null: false
      t.bigserial "big", null: false
    end
    # Types that only the database can decide.
    create_table "unsettled", force: :cascade do |t|
      t.column "version", "pg_lsn"
    end
  end
end
