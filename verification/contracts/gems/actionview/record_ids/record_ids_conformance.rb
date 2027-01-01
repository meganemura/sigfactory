# frozen_string_literal: true

# Calls dom_id on the module that holds it, with records and classes of its
# own, and hands the contract the class of what each call gave. It loads no
# application.

require_relative "../../../conformance"

Contracts::Conformance.run("record_ids", application: false, plan: :required) do |check|
  require "active_model"
  require "action_view"

  parcel = Class.new do
    include ActiveModel::Model

    attr_accessor :id

    def self.name = "Parcel"
    def persisted? = !id.nil?
  end
  # A model whose name gives a param_key that is no String, as one that
  # answers model_name with an object of its own may.
  named = Class.new(parcel) { def self.model_name = Struct.new(:param_key).new(:parcel) }
  ids = ActionView::RecordIdentifier

  check.holds("dom_id takes a record and a prefix, and is Action View's own") do
    ids.instance_method(:dom_id).then { _1.owner == ids && _1.parameters == [[:req, :record_or_class], [:opt, :prefix]] }
  end
  given = check.observing do
    check.holds("dom_id joins the prefix, the name, and the key") do
      [ids.dom_id(parcel.new(id: 4)), ids.dom_id(parcel.new(id: 4), :edit), ids.dom_id(parcel.new), ids.dom_id(parcel)] == %w[parcel_4 edit_parcel_4 new_parcel new_parcel]
    end
    check.holds("dom_id raises for nil") do
      ids.dom_id(nil)
      false
    rescue ArgumentError
      true
    end
    {
      "a saved record" => ids.dom_id(parcel.new(id: 4)), "a saved record with a prefix" => ids.dom_id(parcel.new(id: 4), :edit),
      "a new record" => ids.dom_id(parcel.new), "a new record with a prefix" => ids.dom_id(parcel.new, :edit),
      "a class" => ids.dom_id(parcel), "a class with a prefix" => ids.dom_id(parcel, "edit"),
      "a prefix of false" => ids.dom_id(parcel, false), "a name that is no String" => ids.dom_id(named.new)
    }
  end
  check.saw(given: given.transform_values { _1.class.name })
end
