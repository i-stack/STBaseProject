//
//  STViewControllerLocalization.swift
//  STBaseProject
//
//  Created by 寒江孤影 on 2017/10/4.
//

import UIKit

private var st_vcTitleKeyAssociation: UInt8   = 0
private var st_navPromptKeyAssociation: UInt8 = 0

public extension STBaseViewController {

    @objc func st_updateLocalizedTexts() {
        self.st_applyTitleLocalization()
        self.updateLocalizedTextsInView(self.view)
        self.st_refreshAccessibilityFallbacks()
    }

    private func st_applyTitleLocalization() {
        if st_vcTitleKey == nil, let raw = self.title, !raw.isEmpty {
            st_vcTitleKey = raw
        }
        if let key = st_vcTitleKey {
            self.titleLabel.text = Bundle.st_localizedString(key: key)
        }

        if st_navPromptKey == nil, let raw = navigationItem.prompt, !raw.isEmpty {
            st_navPromptKey = raw
        }
        if let key = st_navPromptKey {
            navigationItem.prompt = Bundle.st_localizedString(key: key)
        }
    }

    private func updateLocalizedTextsInView(_ view: UIView?) {
        guard let view = view else { return }
        if let localizable = view as? STLocalizable {
            localizable.st_updateLocalizedText()
        }
        for subview in view.subviews {
            updateLocalizedTextsInView(subview)
        }
    }

    private var st_vcTitleKey: String? {
        get { objc_getAssociatedObject(self, &st_vcTitleKeyAssociation) as? String }
        set { objc_setAssociatedObject(self, &st_vcTitleKeyAssociation, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC) }
    }

    private var st_navPromptKey: String? {
        get { objc_getAssociatedObject(self, &st_navPromptKeyAssociation) as? String }
        set { objc_setAssociatedObject(self, &st_navPromptKeyAssociation, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC) }
    }
}
