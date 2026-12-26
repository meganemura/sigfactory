# frozen_string_literal: true

# A model hands the lookup to all. The methods of the relation also
# reach the same replacement after another query changes the scope.
files = {
  "app/models/token_swap.rb" => <<~RUBY
    class TokenSwap
      def self.go
        ActiveRecord::Relation.class_eval { def find_by_token_for(*) = 7 }
      end
    end
  RUBY
}
rows = []
%w[Letter Memo].each do |model|
  methods = []
  ["", ".all", ".where(id: 0)", ".limit(1)", ".order(:id)", ".offset(1)", ".distinct",
   ".all.where(id: 0)", ".where(id: 0).limit(1)", ".where(id: 0).order(:id)"].each_with_index do |query, i|
    call = "#{model}#{query}.find_by_token_for(:visit, 'none')"
    methods << "  def self.fetch_#{i} = #{call}"
    rows << [call, nil, "7", "#{model}.fetch_#{i}"]
  end
  methods << "  def self.number = 1"
  rows << ["#{model} control", nil, "1", "#{model}.number"]
  files["app/models/#{model.downcase}.rb"] = <<~RUBY
    class #{model} < ApplicationRecord
      self.table_name = "orders"
      generates_token_for :visit
    #{methods.join("\n")}
    end
  RUBY
end
SHOP = { "write" => files }.freeze
CASES = rows.freeze
