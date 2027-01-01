# frozen_string_literal: true

SHOP = { "write" => {
  "app/models/parcel_preload.rb" => <<~SRC
    class ParcelPreload
      def basic = Order.all.skip_preloading!
      def repeated = Order.where(id: 1).skip_preloading!.skip_preloading!
      def ignored = Order.all.skip_preloading! { :unused }
      def associated = Order.new.line_items.where(id: 1).skip_preloading!
      def delegated = Order.new.line_items.skip_preloading!
      def control = 42
    end
  SRC
} }.freeze
# The classes observed in Shop on Active Record 8.1.4.1. The proxy returns
# its scope, so the last query gives an association relation too.
ROWS = "Instance[%w[Order::ActiveRecord_Relation ActiveRecord::Relation]]"
ITEMS = "Instance[%w[LineItem::ActiveRecord_AssociationRelation ActiveRecord::AssociationRelation ActiveRecord::Relation]]"
CASES = [
  ["basic", nil, ROWS, "ParcelPreload#basic"],
  ["repeated", nil, ROWS, "ParcelPreload#repeated"],
  ["ignored", nil, ROWS, "ParcelPreload#ignored"],
  ["associated", nil, ITEMS, "ParcelPreload#associated"],
  ["delegated", nil, ITEMS, "ParcelPreload#delegated"],
  ["control", nil, "42", "ParcelPreload#control"]
].freeze
