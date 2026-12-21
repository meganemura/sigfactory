# frozen_string_literal: true

# A standalone, in-memory fixture. Run in a Ruby with Active Record and
# sqlite3 available. Never connect to an application database.
require "active_record"
require "sqlite3"
require_relative "reader_contracts"

module VerifiedChanges
  module ReaderReplay
    module_function

    class Item < ActiveRecord::Base
      self.table_name = "items"
    end

    def slots(item, original)
      prefix = []
      item.singleton_class.ancestors.each do |owner|
        names = owner.instance_methods(false) + owner.private_instance_methods(false)
        unless names.include?(:label)
          prefix << "some .miss"
          next
        end
        return nil unless owner == original.owner && owner.instance_method(:label) == original &&
                          item.method(:label).owner == original.owner
        return prefix << "some (.body 1)"
      end
      nil
    end

    def observe(item, original, db)
      return :unsaved unless item.persisted?
      return :dirty if item.changed? || item.attribute_changed_in_place?(:label)
      return :override unless slots(item, original)
      return :schema unless Item.columns_hash.fetch("label").then { |c| c.type == :string && !c.null }
      return :snapshot unless item.id == 1 && item.has_attribute?(:label) &&
                              db.select_rows("SELECT id, label FROM items") == [[1, "ruby"]] &&
                              item.attribute_in_database(:label) == "ruby" && item.label == "ruby"
      :checked
    end

    def run
      ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
      db = Item.connection
      db.create_table(:items) { |t| t.string :label, null: false }
      item = Item.create!(label: "ruby").reload
      original = Item.send(:generated_attribute_methods).instance_method(:label)
      check = ->(obj) { observe(obj, original, db) }
      results = { loaded: check.call(item), new_record: check.call(Item.new) }
      chain = slots(item, original) or raise "missing generated reader"
      concrete = chain.map { _1.delete_prefix("some ") }
      item.label = nil
      results[:assigned] = check.call(item)
      item.reload
      item.label << "!"
      results[:mutated] = check.call(item)
      item.reload
      results[:reloaded] = check.call(item)
      raise "lookup changed on reload" unless slots(item, original) == chain
      db.execute("UPDATE items SET label = 'changed' WHERE id = 1")
      results[:stale] = check.call(item)
      db.execute("UPDATE items SET label = 'ruby' WHERE id = 1")
      item.define_singleton_method(:label) { nil }
      results[:singleton] = check.call(item)
      Item.define_method(:label) { nil }
      results[:class_override] = check.call(Item.find(1))
      expected = { loaded: :checked, new_record: :unsaved, assigned: :dirty, mutated: :dirty,
                   reloaded: :checked, stale: :snapshot, singleton: :override, class_override: :override }
      raise results.inspect unless results == expected

      Constructor.verify(<<~LEAN, models: ReaderContracts::MODELS)
        import GeneratedReader
        open GeneratedReader Columns PartialLookup
        def observed : List (Option Lookup.Slot) := [#{chain.join(', ')}]
        def dbRow : Row := ⟨1, .varchar "ruby"⟩
        def required : Decl := ⟨.string, some false⟩
        theorem replay (v : MethodInput.Values) (chain : List Lookup.Slot)
            (fit : Fits observed chain) (other : Nat) :
            v.has .text (invoke v chain 1 (.loaded dbRow.value) other) := by
          apply checked 1 required observed (by decide) chain fit v other [dbRow] (some 1) dbRow
          · rfl
          · intro r hr
            simp at hr
            subst r
            exact rfl
        def actual : List Lookup.Slot := [#{concrete.join(', ')}]
        theorem observedFit : Fits observed actual := by
          #{chain.map { "apply Fits.known" }.join("\n  ")}
          exact Fits.nil
        theorem replayObserved (v : MethodInput.Values) (other : Nat) :
            v.has .text (invoke v actual 1 (.loaded dbRow.value) other) :=
          replay v actual observedFit other
        #print axioms replayObserved
      LEAN
      { active_record: ActiveRecord::VERSION::STRING, sqlite: SQLite3::SQLITE_VERSION, results: results }
    end
  end
end

puts JSON.pretty_generate(VerifiedChanges::ReaderReplay.run) if $PROGRAM_NAME == __FILE__
