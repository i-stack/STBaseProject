//
//  STPermissionTests.swift
//  STBaseProjectTests
//

import AppTrackingTransparency
import AVFoundation
import Contacts
import CoreLocation
import Photos
import Testing
import UserNotifications
@testable import STBaseProject

// MARK: - 元信息

@Suite("权限实现元信息")
@MainActor
struct STPermissionMetadataTests {

    @Test("相机与麦克风")
    func avCapture() {
        let camera = STCameraPermission()
        #expect(camera.kind == .camera)
        #expect(camera.requiredInfoPlistKeys == ["NSCameraUsageDescription"])

        let microphone = STMicrophonePermission()
        #expect(microphone.kind == .microphone)
        #expect(microphone.requiredInfoPlistKeys == ["NSMicrophoneUsageDescription"])
    }

    @Test("相册按访问级别区分种类与用途描述")
    func photoLibrary() {
        let readWrite = STPhotoLibraryPermission(accessLevel: .readWrite)
        #expect(readWrite.kind == .photoLibrary)
        #expect(readWrite.requiredInfoPlistKeys == ["NSPhotoLibraryUsageDescription"])

        let addOnly = STPhotoLibraryPermission(accessLevel: .addOnly)
        #expect(addOnly.kind == .photoLibraryAddOnly)
        #expect(addOnly.requiredInfoPlistKeys == ["NSPhotoLibraryAddUsageDescription"])

        // 默认读写。
        #expect(STPhotoLibraryPermission().kind == .photoLibrary)
    }

    @Test("通知无需用途描述且默认请求横幅/声音/角标")
    func notifications() {
        let permission = STNotificationPermission()
        #expect(permission.kind == .notifications)
        #expect(permission.requiredInfoPlistKeys.isEmpty)
        #expect(permission.options == [.alert, .sound, .badge])
    }

    @Test("定位按范围区分种类与用途描述")
    func location() {
        let whenInUse = STLocationPermission(scope: .whenInUse)
        #expect(whenInUse.kind == .locationWhenInUse)
        #expect(whenInUse.requiredInfoPlistKeys == ["NSLocationWhenInUseUsageDescription"])

        let always = STLocationPermission(scope: .always)
        #expect(always.kind == .locationAlways)
        #expect(always.requiredInfoPlistKeys == ["NSLocationAlwaysAndWhenInUseUsageDescription"])

        #expect(STLocationPermission().kind == .locationWhenInUse)
    }

    @Test("通讯录")
    func contacts() {
        let permission = STContactsPermission()
        #expect(permission.kind == .contacts)
        #expect(permission.requiredInfoPlistKeys == ["NSContactsUsageDescription"])
    }

    @Test("广告追踪")
    func tracking() {
        let permission = STTrackingPermission()
        #expect(permission.kind == .tracking)
        #expect(permission.requiredInfoPlistKeys == ["NSUserTrackingUsageDescription"])
    }
}

// MARK: - 状态映射

@Suite("系统状态映射")
struct STPermissionMappingTests {

    @Test("AVFoundation")
    func avCapture() {
        #expect(STAVCapture.map(.authorized) == .authorized)
        #expect(STAVCapture.map(.notDetermined) == .notDetermined)
        #expect(STAVCapture.map(.denied) == .denied)
        #expect(STAVCapture.map(.restricted) == .restricted)
    }

    @Test("PhotoKit")
    func photoLibrary() {
        #expect(STPhotoLibraryPermission.map(.authorized) == .authorized)
        #expect(STPhotoLibraryPermission.map(.limited) == .limited)
        #expect(STPhotoLibraryPermission.map(.notDetermined) == .notDetermined)
        #expect(STPhotoLibraryPermission.map(.denied) == .denied)
        #expect(STPhotoLibraryPermission.map(.restricted) == .restricted)
    }

    @Test("UserNotifications")
    func notifications() {
        #expect(STNotificationPermission.map(.authorized) == .authorized)
        #expect(STNotificationPermission.map(.provisional) == .provisional)
        // App Clip 的临时授权按已授权处理。
        #expect(STNotificationPermission.map(.ephemeral) == .authorized)
        #expect(STNotificationPermission.map(.notDetermined) == .notDetermined)
        #expect(STNotificationPermission.map(.denied) == .denied)
    }

    @Test("CoreLocation")
    func location() {
        #expect(STLocationPermission.map(.authorizedWhenInUse) == .authorized)
        #expect(STLocationPermission.map(.authorizedAlways) == .authorized)
        #expect(STLocationPermission.map(.notDetermined) == .notDetermined)
        #expect(STLocationPermission.map(.denied) == .denied)
        #expect(STLocationPermission.map(.restricted) == .restricted)
    }

    @Test("Contacts")
    func contacts() {
        #expect(STContactsPermission.map(.authorized) == .authorized)
        #expect(STContactsPermission.map(.notDetermined) == .notDetermined)
        #expect(STContactsPermission.map(.denied) == .denied)
        #expect(STContactsPermission.map(.restricted) == .restricted)
        if #available(iOS 18.0, *) {
            #expect(STContactsPermission.map(.limited) == .limited)
        }
    }

    @Test("AppTrackingTransparency")
    func tracking() {
        #expect(STTrackingPermission.map(.authorized) == .authorized)
        #expect(STTrackingPermission.map(.notDetermined) == .notDetermined)
        #expect(STTrackingPermission.map(.denied) == .denied)
        #expect(STTrackingPermission.map(.restricted) == .restricted)
    }
}
