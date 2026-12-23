# frozen_string_literal: true

# Calls that Active Record answers and `sigfactory check` refuses, where the
# value comes from a variable: a hash of attributes, a direction by a
# computed column, a text for an enum, and a Time beside a TimeWithZone.
# Copy the file to app/services of a booted shop. `Hashes.run` runs every
# one, so each line that check prints for it is a false finding.
#
# On main d6f25f9b with Rails 8.1, Steep and scarp refuse all 14 lines. Nine
# hand a model a hash with symbol keys from a variable: the overloads of
# create!, new, update!, assign_attributes, where, and find_by take keywords,
# a record type, or a Hash with String keys. An overload for a Hash with
# Symbol keys would also take misspelled keywords, so the place to let such a
# call pass is the refusal: where the argument is one expression that is no
# hash literal and no keywords. Where the variable is written once with a
# literal, its keys can still be checked.
class Hashes
  def self.keywords_create(**attributes) = Customer.create!(attributes)
  def self.keywords_new(**attributes) = Coupon.new(attributes)
  def self.keywords_where(**filters) = Customer.where(filters)
  def self.keywords_find(**filters) = Customer.find_by(filters)

  def self.local_create(name, email)
    attributes = { name: name, email: email }
    Customer.create!(attributes)
  end

  def self.local_grown(name)
    attributes = { name: name }
    attributes[:email] = "x" if name
    Customer.new(attributes)
  end

  def self.local_assigned(name)
    customer = Customer.new
    changes = { name: name }
    customer.assign_attributes(changes)
    customer
  end

  def self.local_updated(name)
    customer = Customer.first!
    changes = { name: name }
    customer.update!(changes)
  end

  def self.local_where(name)
    filters = { name: name }
    Customer.where(filters)
  end

  def self.computed_column(column) = Order.order(column => :desc)
  def self.earlier = Time.now < Time.current
  def self.since = Time.now - Time.current
  def self.enum_text = Order.where(status: "PAID".downcase)
  def self.enum_symbol = Order.where(status: "paid".to_sym)

  def self.run
    ActiveRecord::Base.transaction do
      Customer.create!(name: "a")
      keywords_create(name: "a") && keywords_new(code: "a") && keywords_where(name: "a").to_a && keywords_find(name: "a")
      local_create("b", "c")
      local_grown("b")
      local_assigned("b")
      local_updated("b")
      local_where("b").to_a
      computed_column(:total).to_a
      [earlier, since, enum_text.to_a, enum_symbol.to_a]
      raise ActiveRecord::Rollback
    end
    "every call ran"
  end
end
