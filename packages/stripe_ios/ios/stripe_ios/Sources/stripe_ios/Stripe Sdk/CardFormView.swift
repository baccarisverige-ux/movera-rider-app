import Foundation
import UIKit
import Stripe
@_spi(STP) import StripePaymentsUI
#if canImport(stripe_objc)
import stripe_objc
#endif

class CardFormView: UIView, STPCardFormViewDelegate, STPCardFormViewInternalDelegate {
    public var cardForm: STPCardFormView?
    
    public var cardParams: STPPaymentMethodCardParams? = nil
    
    @objc var dangerouslyGetFullCardDetails: Bool = false
    @objc var onFormComplete: RCTDirectEventBlock?
    @objc var autofocus: Bool = false
    @objc var disabled: Bool = false
    @objc var preferredNetworks: Array<Int>? {
        didSet {
            setPreferredNetworks()
        }
    }
    
    override func didSetProps(_ changedProps: [String]!) {
        if let cardForm = self.cardForm {
            cardForm.removeFromSuperview()
        }
        
        let style = self.cardStyle["type"] as? String == "borderless" ? STPCardFormViewStyle.borderless : STPCardFormViewStyle.standard
        let _cardForm = STPCardFormView(billingAddressCollection: .automatic, style: style, postalCodeRequirement: .upe)
        _cardForm.delegate = self
        _cardForm.isUserInteractionEnabled = !disabled
        // Movera (rider 177, owner 2026-12-27): the form is light by itself.
        // setStyles paints it white but Stripe's text, lines and pictures
        // follow the phone: in dark mode one typed white on white.
        _cardForm.overrideUserInterfaceStyle = .light
        
        if autofocus == true {
            let _ = _cardForm.becomeFirstResponder()
        }
        
        self.cardForm = _cardForm
        self.addSubview(_cardForm)
        setStyles()
        setPreferredNetworks()
    }
    
    @objc var cardStyle: NSDictionary = NSDictionary() {
        didSet {
            setStyles()
        }
    }
    
    func cardFormView(_ form: STPCardFormView, didChangeToStateComplete complete: Bool) {
        if onFormComplete != nil {
            let brand = STPCardValidator.brand(forNumber: cardForm?.cardParams?.card?.number ?? "")
            var cardData: [String: Any?] = [
                "expiryMonth": cardForm?.cardParams?.card?.expMonth ?? NSNull(),
                "expiryYear": cardForm?.cardParams?.card?.expYear ?? NSNull(),
                "complete": complete,
                "brand": Mappers.mapFromCardBrand(brand) ?? NSNull(),
                "last4": cardForm?.cardParams?.card?.last4 ?? "",
                "postalCode": cardForm?.cardParams?.billingDetails?.address?.postalCode ?? "",
                "country": cardForm?.cardParams?.billingDetails?.address?.country
            ]
            
            if (dangerouslyGetFullCardDetails) {
                cardData["number"] = cardForm?.cardParams?.card?.number ?? ""
                cardData["cvc"] = cardForm?.cardParams?.card?.cvc ?? ""
            }
            if (complete) {
                self.cardParams = cardForm?.cardParams?.card
            } else {
                self.cardParams = nil
            }
            onFormComplete!(cardData as [AnyHashable : Any])
        }
    }
    
    func focus() {
        let _ = cardForm?.becomeFirstResponder()
    }
    
    func blur() {
        let _ = cardForm?.resignFirstResponder()
    }
    
    func setStyles() {
        if let backgroundColor = cardStyle["backgroundColor"] as? String {
            cardForm?.backgroundColor = UIColor(hexString: backgroundColor)
        }
        /**
         The following reveals a bug in STPCardFormView where there's a extra space in the layer,
         and thus must remain commented out for now.
         
         if let borderWidth = cardStyle["borderWidth"] as? Int {
         cardForm?.layer.borderWidth = CGFloat(borderWidth)
         } else {
         cardForm?.layer.borderWidth = CGFloat(0)
         }
         
         */
        if let borderColor = cardStyle["borderColor"] as? String {
            cardForm?.layer.borderColor = UIColor(hexString: borderColor).cgColor
        }
        if let borderRadius = cardStyle["borderRadius"] as? Int {
            cardForm?.layer.cornerRadius = CGFloat(borderRadius)
        }
        if let cursorColor = cardStyle["cursorColor"] as? String {
            cardForm?.tintColor = UIColor(hexString: cursorColor)
        }
        // if let disabledBackgroundColor = cardStyle["disabledBackgroundColor"] as? String {
        //     cardForm?.disabledBackgroundColor = UIColor(hexString: disabledBackgroundColor)
        // }
    }
    
    func setPreferredNetworks() {
        if let preferredNetworks = preferredNetworks {
            cardForm?.preferredNetworks = preferredNetworks.map(Mappers.intToCardBrand).compactMap { $0 }
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
    }
    
    override func layoutSubviews() {
        cardForm?.frame = self.bounds
        reportHeight()
    }
    
    // Movera (job 15): the height Stripe's form needs now, told to the app
    // when it changes (the postal code row comes and goes with the country,
    // the rows grow with the iPhone's text size). Never the card's contents.
    var onFormHeight: ((CGFloat) -> Void)?
    private var reportedHeight: CGFloat = 0
    
    private func reportHeight() {
        guard let onFormHeight = onFormHeight, let cardForm = cardForm, bounds.width > 0 else {
            return
        }
        let needed = ceil(cardForm.systemLayoutSizeFitting(
            CGSize(width: bounds.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height)
        guard needed >= 100, needed <= 600, needed != reportedHeight else { return }
        reportedHeight = needed
        onFormHeight(needed)
    }
    
    // Called before the postal code row has come or gone: measured after it.
    func cardFormView(_ form: STPCardFormView, didUpdateSelectedCountry countryCode: String?) {
        DispatchQueue.main.async { [weak self] in self?.reportHeight() }
    }
    
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        setNeedsLayout()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
