# frozen_string_literal: true

require_relative "nominal_arguments"
require_relative "reflected_roots"

module Chain
  # Separate hypothesis: Rails association readers obey the reflected
  # target/proxy contract on normal return. Retain receiver review costs.
  class ReflectedReaders < NominalSeeds
    def initialize(table,late,models,pins)
      super(table,late)
      @models = models.group_by { |m| m.fetch("name").delete_prefix("::") }
      @pins = pins
    end

    def generated?(path,line)
      return false unless String === path && path.end_with?("/lib/active_record/associations/builder/association.rb")
      return false unless Integer === line && line.positive?
      source = @pins.pinned_source(path)
      return false unless Array === source
      text = File.readlines(source.last)[line-1]&.strip
      text == 'def #{name}' || text&.start_with?("ActiveSupport::CodeGenerator.batch(model.generated_association_methods,")
    rescue SystemCallError
      false
    end

    def result(token)
      (raw,eigen,name),context = JSON.parse(token.delete_prefix("external:"))
      return unless eigen == false && context.nil?
      owner = raw.delete_prefix("::")
      base = owner.delete_suffix("::GeneratedAssociationMethods")
      return if base == owner || !@models[base]&.one?
      entries = @models[base].first.fetch("associations",[]).select { |a| a["name"] == name }
      return unless entries.one?
      a = entries.first
      return unless a["polymorphic"] == false && String === a["model"]
      target = a["model"].delete_prefix("::")
      return unless @models[target]&.one? && @modules.key?(target)
      actual,singleton,info = lookup(base,false,name)
      return unless actual == owner && !singleton && Array === info && info[2] == name
      return unless generated?(*info.take(2))
      case [a["macro"],a["collection"]]
      when ["belongs_to",false],["has_one",false] then ["::#{target}","nil"]
      when ["has_many",true],["has_and_belongs_to_many",true] then ["::ActiveRecord::Associations::CollectionProxy"]
      end
    end

    def edges(extra)
      extra.grep(/^external:/).to_h { |key| [key,result(key)] }.compact
    end
  end
end
