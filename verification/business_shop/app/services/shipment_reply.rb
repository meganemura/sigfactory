# frozen_string_literal: true

class ShipmentReply
  def initialize(attributes = {})
    @attributes = attributes.with_indifferent_access
  end

  delegate :present?, to: :@attributes

  def self.fetch(client)
    response = client.call
    new(response) if response
  end

  def self.available?(client)
    fetch(client).tracking? # bug: tracking? - missing reply
  end

  def tracking?
    @attributes.key?(:tracking)
  end
end
