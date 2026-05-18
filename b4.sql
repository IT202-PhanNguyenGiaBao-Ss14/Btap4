-- =========================================================
-- BÀI TẬP: CHỐNG TRÙNG LỊCH BÁC SĨ (DOUBLE-BOOKING)
-- =========================================================
USE RikkeiClinicDB;

-- ---------------------------------------------------------
-- PHẦN A: PHÂN TÍCH KỸ THUẬT
-- ---------------------------------------------------------
/*
1. Số lượng & Sự kiện: Cần tạo 2 Trigger:
   - 1 Trigger cho sự kiện INSERT (Khi thêm lịch hẹn mới).
   - 1 Trigger cho sự kiện UPDATE (Khi dời lịch cũ sang giờ khác).
2. Thời điểm: BEFORE (Phải kiểm tra và chặn trước khi dữ liệu kịp ghi vào Database).
3. Mệnh đề truy vấn (WHERE) xử lý ngoại lệ:
   - Ngoại lệ 1 (Giờ đã hủy coi như trống): Bổ sung điều kiện "status != 'Cancelled'".
   - Ngoại lệ 2 (Không tự trùng với chính mình khi Update): Bổ sung điều kiện "appointment_id != NEW.appointment_id".
*/

-- ---------------------------------------------------------
-- PHẦN B: TRIỂN KHAI MÃ NGUỒN
-- ---------------------------------------------------------

-- Xóa trigger nếu đã tồn tại để tránh lỗi khi chạy lại code
DROP TRIGGER IF EXISTS PreventDoubleBooking_Insert;
DROP TRIGGER IF EXISTS PreventDoubleBooking_Update;

DELIMITER //

-- 1. Trigger kiểm soát khi THÊM MỚI (INSERT)
CREATE TRIGGER PreventDoubleBooking_Insert
BEFORE INSERT ON Appointments
FOR EACH ROW
BEGIN
    DECLARE conflict_count INT;
    
    -- Đếm số lượng lịch khám bị trùng của bác sĩ đó vào cùng thời điểm
    SELECT COUNT(*) INTO conflict_count
    FROM Appointments
    WHERE doctor_id = NEW.doctor_id 
      AND appointment_date = NEW.appointment_date
      AND status != 'Cancelled'; -- Ngoại lệ 1: Bỏ qua các ca đã hủy
      
    -- Nếu có ít nhất 1 ca bị trùng, chặn và báo lỗi
    IF conflict_count > 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Lỗi: Bác sĩ đã có lịch hẹn vào khung giờ này';
    END IF;
END //

-- 2. Trigger kiểm soát khi CẬP NHẬT (UPDATE)
CREATE TRIGGER PreventDoubleBooking_Update
BEFORE UPDATE ON Appointments
FOR EACH ROW
BEGIN
    DECLARE conflict_count INT;
    
    -- Đếm số lượng lịch khám bị trùng
    SELECT COUNT(*) INTO conflict_count
    FROM Appointments
    WHERE doctor_id = NEW.doctor_id 
      AND appointment_date = NEW.appointment_date
      AND status != 'Cancelled' -- Ngoại lệ 1: Bỏ qua các ca đã hủy
      AND appointment_id != NEW.appointment_id; -- Ngoại lệ 2: Bỏ qua chính bản thân ca khám đang được cập nhật
      
    -- Nếu có ít nhất 1 ca bị trùng, chặn và báo lỗi
    IF conflict_count > 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Lỗi: Bác sĩ đã có lịch hẹn vào khung giờ này';
    END IF;
END //

DELIMITER ;

-- ---------------------------------------------------------
-- PHẦN C: KIỂM THỬ NGHIỆM THU (TEST CASES)
-- ---------------------------------------------------------
-- Dữ liệu giả định bác sĩ 101 hiện đang có:
-- ID 104: '2026-06-10 08:30:00' (Pending)
-- ID 106: '2026-05-02 10:00:00' (Cancelled)

-- Kịch bản 1: Lịch mới đưa vào khung giờ hoàn toàn trống -> Thành công.
-- Đặt cho bác sĩ 101 vào ngày 11/06 (Trống)
INSERT INTO Appointments (appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (107, 2, 101, '2026-06-11 08:30:00', 'Pending');

-- Kịch bản 2: Lịch mới đưa vào khung giờ đang có ca 'Pending' -> Bị chặn & Báo lỗi.
-- Cố tình đặt cho bác sĩ 101 vào đúng giờ của ca 104
INSERT INTO Appointments (appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (108, 3, 101, '2026-06-10 08:30:00', 'Pending'); 
-- => Kết quả: Báo lỗi "Lỗi: Bác sĩ đã có lịch hẹn vào khung giờ này".

-- Kịch bản 3: Lịch mới đưa vào khung giờ đang có ca 'Cancelled' -> Thành công.
-- Đặt cho bác sĩ 101 vào đúng giờ của ca 106 (ca này đã bị hủy)
INSERT INTO Appointments (appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (109, 1, 101, '2026-05-02 10:00:00', 'Pending'); 

-- Kịch bản 4: Cập nhật trạng thái một ca khám từ 'Pending' sang 'Completed' -> Thành công (Vượt qua ngoại lệ 2).
-- Nếu không có dòng code "appointment_id != NEW.appointment_id", thao tác này sẽ bị chặn do tự đụng độ với chính nó.
UPDATE Appointments 
SET status = 'Completed' 
WHERE appointment_id = 104;