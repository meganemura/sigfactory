# frozen_string_literal: true

require_relative "reflected_readers"

module Chain
  # Separate trial. Assume standard scalar casts and transparent wrappers.
  # Even NOT NULL columns can be unset on a new record.
  class ReflectedColumns < ReflectedReaders
    SCALARS = {
      "ActiveModel::Type::String" => %w[::String nil].freeze,
      "ActiveModel::Type::Integer" => %w[::Integer nil].freeze,
      "ActiveRecord::ConnectionAdapters::SQLite3Adapter::SQLite3Integer" => %w[::Integer nil].freeze,
      "ActiveModel::Type::Boolean" => %w[true false nil].freeze
    }.freeze

    def generated?(path,line)
      return false unless String === path && path.end_with?("/lib/active_model/attribute_methods.rb")
      return false unless Integer === line && line.positive?
      source = @pins.pinned_source(path)
      return false unless Array === source
      File.readlines(source.last)[line-1]&.strip&.start_with?("ActiveSupport::CodeGenerator.batch(generated_attribute_methods,")
    rescue SystemCallError
      false
    end

    def result(token)
      (raw,eigen,name),context = JSON.parse(token.delete_prefix("external:"))
      return unless eigen == false && context.nil? && !name.end_with?("=")
      owner = raw.delete_prefix("::")
      base = owner.delete_suffix("::GeneratedAttributeMethods")
      return if base == owner || !@models[base]&.one?
      columns = @models[base].first.fetch("attributes",[]).select { |a| a["name"] == name }
      return unless columns.one?
      type = SCALARS[columns.first["type"]]
      return unless type
      actual,singleton,info = lookup(base,false,name)
      return unless actual == owner && !singleton && Array === info && info[2] == name
      type if generated?(*info.take(2))
    end
  end
end
