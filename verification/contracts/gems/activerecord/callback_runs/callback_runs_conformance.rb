# frozen_string_literal: true

# Saves, updates, and destroys records on a table of its own in memory with
# a callback of each kind, as the name of a method, as a block, and as a
# block with a parameter. One callback at a time gives false or throws
# :abort. It hands the contract what self was, which callbacks ran, whether
# the row was written, and what the call gave.

require_relative "../../../conformance"

HOOKS = %i[before_validation before_save before_create before_update before_destroy after_create after_update after_save after_destroy
           after_create_commit after_update_commit after_destroy_commit].freeze
WRITES = {
  "create" => %w[before_validation before_save before_create after_create after_save after_create_commit],
  "update" => %w[before_validation before_save before_update after_update after_save after_update_commit],
  "destroy" => %w[before_destroy after_destroy after_destroy_commit]
}.freeze

Contracts::Conformance.run("callback_runs", database: :memory, plan: :required) do |check|
  check.table(:sigfactory_called_notes) { |t| t.string :title }

  # A model with what the block registers.
  made = lambda do |&registers|
    Class.new(ActiveRecord::Base) do
      self.table_name = "sigfactory_called_notes"
      def self.name = "SigfactoryCalledNote"
      attr_accessor :odd, :doing

      def ran = @ran ||= []
      def seen = @seen ||= []
      def look = seen << self

      def done(hook)
        ran << hook
        next_value = hook != odd
        throw :abort if !next_value && doing == :abort
        next_value
      end
      class_exec(&registers)
    end
  end
  every = made.call { HOOKS.each { |hook| public_send(hook) { done(hook.to_s) } } }

  # The three writes, on a record that has run nothing yet.
  write = lambda do |model, kind, odd, doing|
    note = kind == "create" ? model.new(title: "new") : model.find(model.insert!({ title: "old" }).rows.dig(0, 0) || model.maximum(:id))
    note.odd = odd
    note.doing = doing
    count = model.count
    gave = begin
      value = case kind
      when "create" then note.save
      when "update" then note.update(title: "new")
      else note.destroy
      end
      value.equal?(note) ? "record" : value.inspect
    rescue UncaughtThrowError => error
      error.tag == :abort ? "raised" : raise
    end
    written = kind == "update" ? model.find(note.id).title == "new" : model.count != count
    [note, [note.ran, written, gave]]
  end

  results = check.observing do
    check.holds("a _commit callback waits for the outer transaction, and none runs where that rolls back") do
      waiting = every.new(title: "one")
      before_commit = every.transaction { waiting.save && waiting.ran.dup }
      dropped = every.new(title: "two")
      every.transaction { dropped.save && raise(ActiveRecord::Rollback) }
      !before_commit.include?("after_create_commit") && waiting.ran.include?("after_create_commit") && !dropped.ran.include?("after_create_commit")
    end
    check.holds("a record created in a transaction and destroyed in a savepoint that rolls back runs after_destroy_commit, and its row is there") do
      note = every.new(title: "one")
      every.transaction do
        note.save!
        every.transaction(requires_new: true) { note.destroy && raise(ActiveRecord::Rollback) }
      end
      note.ran.grep(/_commit\z/) == ["after_destroy_commit"] && every.exists?(note.id)
    end
    check.holds("of two writes of one record in a transaction, a create counts before an update, and a destroy before a create") do
      { "after_create_commit" => ->(note) { note.update!(title: "two") }, "after_destroy_commit" => ->(note) { note.destroy! } }.all? do |hook, again|
        note = every.new(title: "one")
        every.transaction { note.save! && again.call(note) }
        note.ran.select { _1.end_with?("_commit") } == [hook]
      end
    end
    check.holds("one method named to after_create_commit and to after_update_commit runs for the last of the two alone") do
      model = made.call do
        after_create_commit :look
        after_update_commit :look
      end
      note = model.create!(title: "one")
      created = note.seen.size
      note.update!(title: "two")
      [created, note.seen.size] == [0, 1]
    end
    forms = {
      "method" => ->(model, hook) { model.public_send(hook, :look) },
      "block" => ->(model, hook) { model.public_send(hook) { look } },
      "block with a parameter" => ->(model, hook) { model.public_send(hook) { |record| record.equal?(self) && look } }
    }
    selves = HOOKS.to_h do |hook|
      kind = WRITES.keys.find { WRITES.fetch(_1).include?(hook.to_s) }
      [hook.to_s, forms.transform_values do |register|
        model = made.call {}
        register.call(model, hook)
        note, = write.call(model, kind, nil, nil)
        note.seen.one? && note.seen.first.equal?(note) ? "record" : note.seen.map(&:class).inspect
      end]
    end
    quiet = WRITES.keys.to_h { |kind| [kind, write.call(every, kind, nil, nil).last] }
    odd = { "false" => :false, "abort" => :abort }.transform_values do |doing|
      WRITES.to_h { |kind, hooks| [kind, hooks.to_h { |hook| [hook, write.call(every, kind, hook, doing).last] }] }
    end
    { "self" => selves, "quiet" => quiet, **odd }
  end
  check.saw(results:)
end
