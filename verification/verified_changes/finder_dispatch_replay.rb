# frozen_string_literal: true

require_relative "finder_dispatch"

rules = VerifiedChanges::FinderDispatch
pinned = rules.pin
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:probe_notes)

class ProbeNote < ActiveRecord::Base
end

class ProbeNotesController < ActionController::Base
  NEST = Module.nesting
  before_action :load_note

  def show
    render plain: @note.id.to_s
  end

  private

  def load_note
    @note = ProbeNote.find(params[:id])
  end
end

controller = ProbeNotesController
routes = ActionDispatch::Routing::RouteSet.new
routes.draw { resources :probe_notes, only: :show }
node = Prism.parse("def load_note; @note = ProbeNote.find(params[:id]); end").value.statements.body.first
sample = rules.checked_sample(controller, routes.routes, node, nesting: controller::NEST,
                              model: ProbeNote, pinned: pinned)
raise unless rules.check_samples([sample]) == [:renewed]
note = ProbeNote.create!
response = routes.call(Rack::MockRequest.env_for("/probe_notes/#{note.id}"))
raise unless response.first == 200 && response.last.each.to_a.join == note.id.to_s

standard = -> { rules.standard?(controller, controller::NEST, [:ProbeNote], ProbeNote, pinned) }
# Mutate framework definitions only in isolated forked copies.
[
  -> { ProbeNote.define_singleton_method(:find) { |_id| :different } },
  -> { ActiveRecord::Core::ClassMethods.define_method(:find) { |_id| :different } },
  -> { ActiveRecord::Querying.define_method(:find) { |_id| :different } }
].each_with_index do |change, i|
  pid = fork do
    change.call
    raise if standard.call
    if i == 2
      raise unless rules.slots(ProbeNote, pinned) == [".body 1", ".body 0"]
      raise unless ProbeNote.method(:find).super_method.call(1) == :different
    end
  end
  raise unless Process.wait2(pid).last.success?
end
raise unless standard.call
puts "Active Record #{ActiveRecord.version}: request passed and three definition changes rejected"
