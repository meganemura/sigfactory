# frozen_string_literal: true

require "active_record"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:notes)
class Note < ActiveRecord::Base
end

note = Note.create!
%i[find find_by find_by!].each do |finder|
  [note.id, note.id + 1].each do |id|
    prior = @record = Object.new
    arg = finder == :find ? id : { id: id }
    begin
      @record = Note.public_send(finder, arg)
      if id == note.id
        raise unless @record == note
      else
        raise unless finder == :find_by && @record.nil?
      end
    rescue ActiveRecord::RecordNotFound
      raise unless id != note.id && finder != :find_by && @record.equal?(prior)
    end
  end
end
raise unless Note.find([note.id]) == [note] && Note.find([]) == []
puts "Active Record #{ActiveRecord.version}: six assignment outcomes and two array counterexamples passed"
