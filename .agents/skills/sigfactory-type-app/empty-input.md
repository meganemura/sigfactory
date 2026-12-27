# Empty inputs

Trial 1 missed two parameter positions. A separate walkthrough repeated both
errors. Trial 2 left those positions open. The runs used different instructions,
so these counts show a recurring error without isolating its cause.

In Shop, a caller might pass `(items - sold).first` to a helper that forwards
its argument. Even if both lists contain products, the difference can be empty.
A check on `items` alone cannot establish that the helper receives a product.

For the next trial, count affected positions reviewed, omitted nil cases and
positions left open. Keep the candidate only if misses fall on comparable
inputs. Check a second app before treating it as verified.
