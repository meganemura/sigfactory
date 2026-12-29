# frozen_string_literal: true

require_relative "key_screen"

graph = KeyScreen.new
parsed = Prism.parse(<<~SHOP)
  class Item < ApplicationRecord
  end
  class Shop
    def fetch
      @item = Item.find(params[:id])
    end
    def list
      @row = items.find(params[:id])
    end
  end
SHOP
raise unless parsed.success?
graph.visit(parsed.value)
schema = 'create_table "items", force: :cascade do |t|'
id = [:r, "Shop", "fetch"]
raise unless graph.evidence(id, schema) == [:conventional, :raw_lookup]
raise unless graph.evidence([:f, "Shop", "@row"], schema).first == :dynamic
raise unless graph.evidence(id, schema.sub("force:", "primary_key:")).first == :unknown_key
raise unless graph.evidence(id, "").first == :unknown_schema
raise unless graph.evidence(id, schema.sub("force: :cascade", "id: false")).first == :unknown_key
