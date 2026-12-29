# frozen_string_literal: true

require_relative "map_predicates"
require_relative "retention_table"

def observations(producer, values, flags, lengths)
  lengths.flat_map do |n|
    values.product(flags).repeated_permutation(n).map do |pairs|
      xs = pairs.map(&:first)
      decisions = pairs.map(&:last).each
      ys = xs.public_send(producer) { decisions.next }
      cells = Array.new(4, 0)
      pairs.each { |x, b| cells[(x ? 2 : 0) + (b ? 1 : 0)] += 1 }
      [cells, %i[empty? any? none? all? one?].map { ys.public_send(_1) }]
    end
  end
end

def predict_mask(cells, rule)
  mask, test = rule
  n = mask.sum { cells[_1] }
  [n.zero?, n.positive?, n == 1, n > 1].fetch(test)
end

def learn_masks(producer, condition)
  train = observations(producer, [nil, 0], [false, true], 0..3)
  held = observations(producer, [false, "", [], nil], [nil, 0], [5])
  grammar = (0..4).flat_map { |n| [0, 1, 2, 3].combination(n).to_a }.product((0..3).to_a)
  %w[empty any none all one].each_with_index do |op, j|
    fits = grammar.select { |r| train.all? { |cells, labels| predict_mask(cells, r) == labels[j] } }
    raise unless fits.one?
    rule = fits.first
    raise unless held.all? { |cells, labels| predict_mask(cells, rule) == labels[j] }
    conflicts = held.group_by { |c, _| [c[1] + c[3], c[2] + c[3]] }.count do |_, rows|
      rows.map { _1.last[j] }.uniq.size > 1
    end
    warn "#{producer} #{op} #{rule} #{train.size} #{held.size} ambiguous marginals #{conflicts}"
    mask, test = rule
    pred = mask.map { |i| "(#{i < 2 ? '!' : ''}truthy (x a) && #{i.even? ? '!' : ''}b a)" }.join(" || ")
    cmp = ["= 0", "≥ 1", "= 1", "> 1"].fetch(test)
    feature = ["true", "truthy (x a)", "truthy (x a)", "!truthy (x a)", "truthy (x a)"][j]
    puts <<~LEAN
      theorem #{producer}_#{op} {A V : Type} (xs : List A) (x : A → Value V) (b : A → Bool) :
          eval_#{op} ((xs.filter (fun a => #{condition})).map x) = true ↔
          (xs.filter (fun a => #{pred})).length #{cmp} := by
        have eq : (fun a => #{pred}) = (fun a => #{feature} && table_#{producer} (truthy (x a)) (b a)) := by
          funext a
          cases truthy (x a) <;> cases b a <;> rfl
        rw [eq]
        simp only [retention_#{producer}]
        unfold eval_#{op}
        simp [#{["List.isEmpty_iff", "anyCount", "anyCount", "allCount", "List.length_map"][j]}#{j.zero? ? "" : ", List.filter_map, List.filter_filter, Function.comp_def"}] <;> grind
      #print axioms #{producer}_#{op}
    LEAN
  end
end

%i[select reject].each { |producer| learn_masks(producer, infer_retention(producer)) }
