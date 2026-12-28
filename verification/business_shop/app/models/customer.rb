# frozen_string_literal: true

class Customer < ActiveRecord::Base
  default_scope { where(active: true) }
  has_many :orders

  def initials
    name.split.map(&:first).join
  end

  def contact
    emial.downcase # bug: emial - email
  end
end
