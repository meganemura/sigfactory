# frozen_string_literal: true

class BodyError < StandardError; end
class CleanupError < StandardError; end

def actual(plan, initial, handler, cleanup)
  local = initial
  begin
    plan.each do |step|
      case step
      when :assign then local = {}
      when :replace then local = 7
      when :skip then next
      when :leave then return false
      when :fail then raise BodyError
      end
    end
    local
  rescue BodyError
    case handler
    when :read then local
    when :recover then {}
    when :propagate then raise
    end
  ensure
    case cleanup
    when :normal then local = 42
    when :leave then return "override"
    when :fail then raise CleanupError
    end
  end
end

def predict(plan, initial, handler, cleanup)
  return CleanupError if cleanup == :fail
  return "override" if cleanup == :leave

  stop = plan.index { |step| %i[leave fail].include?(step) } || plan.size
  return false if plan[stop] == :leave
  if plan[stop] == :fail
    return BodyError if handler == :propagate
    return {} if handler == :recover
  end

  last = plan.take(stop).reverse.find { |step| %i[assign replace].include?(step) }
  { assign: {}, replace: 7 }.fetch(last, initial)
end

counts = Hash.new(0)
options = [nil, 3, {}].product(%i[read recover propagate], %i[normal leave fail])
%i[assign replace skip leave fail].repeated_permutation(4) do |plan|
  options.each do |initial, handler, cleanup|
    observed = begin
      actual(plan, initial, handler, cleanup)
    rescue BodyError, CleanupError => e
      e.class
    end
    expected = predict(plan, initial, handler, cleanup)
    raise [plan, initial, handler, cleanup].inspect unless observed == expected

    counts[observed.is_a?(Class) ? observed : observed.class] += 1
  end
end
p counts
