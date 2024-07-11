//
//  SuperWall+Loading.swift
//  SuperWall
//
//  Created by chaichai on 2022/12/22.
//

import Foundation
import UIKit
import SuperwallKit
extension SuperPaywall {
    class LoadingView: UIView {
        
        private weak static var shared: LoadingView?
        
        private lazy var activityIndicator: UIActivityIndicatorView = {
            let res = UIActivityIndicatorView()
            res.translatesAutoresizingMaskIntoConstraints = false
#if swift(<5.0)
            res.activityIndicatorViewStyle = .large
#else
            res.style = .large
#endif
            res.color = .white
            res.hidesWhenStopped = true
            return res
        }()
        
        override init(frame: CGRect) {
            super.init(frame: frame)
            
            backgroundColor = UIColor(white: 0, alpha: 0.6)
            setupUI()
        }
        
        fileprivate func start() {
            activityIndicator.startAnimating()
        }
        
        fileprivate func stop() {
            activityIndicator.stopAnimating()
            removeFromSuperview()
        }
        
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
        
        private func setupUI() {
            addSubview(activityIndicator)
            activityIndicator.widthAnchor.constraint(equalToConstant: 100).isActive = true
            activityIndicator.heightAnchor.constraint(equalToConstant: 100).isActive = true
            activityIndicator.centerXAnchor.constraint(equalTo: self.centerXAnchor).isActive = true
            activityIndicator.centerYAnchor.constraint(equalTo: self.centerYAnchor).isActive = true
        }
        
        static func show() {
            guard let window = UIApplication.shared.windows.first(where: { $0.isKeyWindow }) else {
                return
            }
            if Delegate.shared.autoDismiss {
                return
            }
            if let _ = shared {
                return
            }
            let v = LoadingView(frame: window.bounds)
            var cfg = SuperPaywall.Interface.PaywallLockConfig()
            Delegate.shared.curInterface?.loadingStyle?(&cfg)
            v.backgroundColor = cfg.bgColor
            v.activityIndicator.color = cfg.loadingColor
            window.addSubview(v)
            v.start()
            shared = v
        }
        
        static func dismiss() {
            shared?.stop()
        }
        
    }
}
