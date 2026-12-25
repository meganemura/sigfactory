# frozen_string_literal: true

# What Ruby does where the model says that a local keeps its value, or has no
# call. Each line prints the class that arrives at `log`, promised a User.

User = Class.new
class Desk
  def log(user) = puts("#{caller_locations(1, 1).first.base_label}: #{user.class}")

  def by_eval(user, text)
    eval(text)
    log(user)
  end

  def by_rescue
    begin
      user = Integer("x") && User.new
    rescue ArgumentError
      # The write never happened.
    end
    log(user)
  end
end

# `User.new` is `made` in the model, which has no argument.
class Card
  def initialize(user) = Desk.new.log(user)
end

Desk.new.by_eval(User.new, "user = 1")
Desk.new.by_rescue
Card.new(1)
