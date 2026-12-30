# frozen_string_literal: true

# Holds what the readers of columns and associations give to their types, for
# watch.rb. Rails writes these readers while the app runs, in no file of the
# app, so they are told by the class of the record and the reader's name.
module HeldTypes
  module ModelReaders
    READERS = PLAN.fetch("models", []).select { _1["shapes"].any? && _1["kind"] != "untyped" }.group_by { _1["model"] }
                  .transform_values { |rows| rows.group_by { _1["reader"].to_sym } }
    NAMES = READERS.values.flat_map(&:keys).to_h { [_1, true] }
    @above = {}.compare_by_identity

    class << self
      # A raise ends a reader with a nil that is no value of it.
      def called(tp) = (Thread.current[:held_reads] ||= []).push([tp.callee_id, Thread.current[:held_raises].to_i])

      def returned(tp)
        reads = Thread.current[:held_reads] || []
        at = reads.rindex { _1[0] == tp.callee_id }
        frame = at && reads.slice!(at..).first
        record = tp.self
        return if Module === record || !KIND.bind_call(record, Kernel)

        klass = CLASS.bind_call(record)
        rows = rows_of(klass, tp.callee_id)
        # Only the body that answers the call gives the reader's value, and not one that it asks by super.
        return if rows.empty? || !BODY.bind_call(klass, tp.callee_id).owner.equal?(tp.defined_class)

        value = tp.return_value
        fresh = IVAR.bind_call(record, :@new_record) == true
        rows.each do |row|
          next if row["state"] && row["state"] != (fresh ? "new" : "saved")
          next Tally.row(row["id"])["left"] += 1 if nil.equal?(value) && (frame.nil? || frame[1] != Thread.current[:held_raises].to_i)

          id, said = Tally.put(row["id"], value, row["shapes"], record, result: true)
          next unless said.is_a?(String)

          Trace.nils << [id, said] if nil.equal?(value)
          seen = Tally.row(id)["no"][said]
          seen["assigned"] = seen["assigned"].to_i + 1 if nil.equal?(value) && assigned?(record, row["column"])
        end
      end

      private

      # A model's reader answers for each model below it too.
      def rows_of(klass, name)
        kept = @above[klass] || ANCESTORS.bind_call(klass).filter_map { READERS[NAME.bind_call(_1)] if Class === _1 }
        @above[klass] = kept if Trace.lasts?(klass)
        kept.flat_map { _1.fetch(name, []) }
      end

      # Whether code gave the column a nil that no row holds yet. That a saved
      # record has no nil in a NOT NULL column speaks of what the database holds.
      def assigned?(record, column)
        return false unless column

        IVAR.bind_call(record, :@attributes)[column].changed?
      rescue StandardError
        false
      end
    end
  end
end
