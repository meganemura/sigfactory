# frozen_string_literal: true

def observe(roots, method, children, values, snapshot: false)
  queue = roots.dup
  receiver = snapshot ? queue.dup : queue
  seen = []
  result = receiver.public_send(method) do |node|
    seen << node
    queue.concat(children.fetch(node))
    value = values.fetch(node)
    break :token if value == :escape

    value
  end
  [result, seen]
end

def model(roots, method, children, values)
  pending = roots.dup
  seen = []
  stop = method == :any?
  until pending.empty?
    node = pending.shift
    seen << node
    pending.concat(children.fetch(node))
    value = values.fetch(node)
    return [:token, seen] if value == :escape
    return [stop, seen] if !!value == stop
  end
  [!stop, seen]
end

plans = different_results = different_visits = missed_breaks = 0
# Zero denotes a root. Positive numbers are one-based indices of earlier nodes.
[0, 1].product([0, 1, 2], [0, 1, 2, 3]).each do |parents|
  children = Array.new(4) { [] }
  roots = [0]
  parents.each_with_index do |parent, index|
    destination = parent.zero? ? roots : children.fetch(parent - 1)
    destination << index + 1
  end
  [nil, false, true, :truthy, :escape].repeated_permutation(4) do |values|
    [:any?, :all?].each do |method|
      inputs = [roots, method, children, values]
      actual = observe(*inputs)
      prediction = model(*inputs)
      abort [inputs, actual, prediction].inspect unless actual == prediction

      snapshot = observe(*inputs, snapshot: true)
      plans += 1
      different_results += 1 if actual.first != snapshot.first
      different_visits += 1 if actual.last != snapshot.last
      missed_breaks += 1 if actual.first == :token && snapshot.first != :token
    end
  end
end
p plans: plans, different_results: different_results, different_visits: different_visits, missed_breaks: missed_breaks
