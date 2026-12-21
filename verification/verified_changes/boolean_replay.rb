# frozen_string_literal: true

# Standalone fixture. Only the in-memory table created here is used.
require "active_record"
require "sqlite3"
require_relative "reader_observations"

module VerifiedChanges
  module BooleanReplay
    module_function

    def prefix_for(object, selector, ancestors, original, id)
      prefix = []
      ancestors.each do |owner|
        unless owner.instance_methods(false).include?(selector) || owner.private_instance_methods(false).include?(selector)
          prefix << ".miss"
          next
        end
        raise "dispatch changed" unless owner == original.owner && owner.instance_method(selector) == original &&
                                        object.method(selector).owner == owner
        return prefix << "(.body #{id})"
      end
      raise "missing dispatch"
    end

    def certificate(record, cell, baseline)
      flag = record.visible
      getter = prefix_for(record, :visible, record.singleton_class.ancestors, baseline, 1)
      neg = prefix_for(flag, :!, flag.class.ancestors, BasicObject.instance_method(:!), 0)
      expected = (!flag) ? ".trueValue" : ".falseValue"
      id = record.id
      <<~LEAN
        namespace Sample#{id}
        def observed : List (Option Lookup.Slot) := [#{getter.map { "some #{_1}" }.join(", ")}]
        def actual : List Lookup.Slot := [#{getter.join(", ")}]
        def neg : List Lookup.Slot := [#{neg.join(", ")}]
        def row : Columns.Row := ⟨#{id}, #{cell}⟩
        theorem replay (custom : Truthiness.Value) :
            run (fun _ => neg) custom
              (ScalarReader.invoke actual 1 .boolean false (.loaded row.value) none) = some #{expected} := by
          have fits : PartialLookup.Fits observed actual := by
            #{getter.map { "apply PartialLookup.Fits.known" }.join("\n    ")}
            exact PartialLookup.Fits.nil
          have ok : ∀ r ∈ [row], ScalarReader.valid .boolean true r.value := by
            intro r hr
            simp at hr
            subst r
            simp [row, ScalarReader.valid]
          have dispatch : ∀ x, ScalarReader.decode .boolean false row.value = some x →
              ∃ i, Lookup.accepts neg i 0 = true := fun _ _ => ⟨#{neg.size - 1}, by decide⟩
          exact checked true 1 observed (by decide) actual fits none [row] (some #{id})
            row rfl ok (fun _ => neg) custom dispatch
        end Sample#{id}
      LEAN
    end

    def run
      ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
      db = ActiveRecord::Base.connection
      db.create_table(:examples) { |t| t.boolean :visible }
      model = Class.new(ActiveRecord::Base)
      model.table_name = "examples"
      model.define_attribute_methods
      original = model.send(:generated_attribute_methods).instance_method(:visible)
      code = +"import BooleanObservation\nopen BooleanObservation\n"
      outcomes = [nil, false, true].map do |value|
        record = model.create!(visible: value).reload
        raw = db.select_value("SELECT visible FROM examples WHERE id = #{Integer(record.id)}")
        cell = { nil => ".null", 0 => ".integer 0", 1 => ".integer 1" }.fetch(raw)
        raise "unexpected value" unless record.visible.equal?(value) && !record.changed?
        code << certificate(record, cell, original)
        [raw, record.visible, !record.visible]
      end
      Constructor.verify(code, models: ReaderObservations::MODELS)
      outcomes
    end
  end
end

puts JSON.generate(VerifiedChanges::BooleanReplay.run) if $PROGRAM_NAME == __FILE__
