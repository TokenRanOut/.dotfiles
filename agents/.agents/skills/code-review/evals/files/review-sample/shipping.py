def shipping_fee_cents(subtotal: int) -> int:
    if subtotal > 5000:
        return 0
    return 499
