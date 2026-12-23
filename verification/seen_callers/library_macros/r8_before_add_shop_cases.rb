SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ca1.rb" => "class Ca1 < ApplicationRecord\n  self.table_name = \"customers\"\n  has_many :orders, foreign_key: :customer_id, before_add: [:held, :a1].join(\"_\").to_sym\n  attr_reader :kept\n  def one = held_a1(1)\n\n  private\n\n  def held_a1(item) = @kept = item\nend\n"} }.freeze
RUN = "Ca1.new.tap { |c| c.orders.build }.kept"
CASES = [["r8 before_add", nil, ":odd", "Ca1#held_a1(item)"], ["r8 plain", nil, "1", "K0a#held_k0a(item)"]].freeze
