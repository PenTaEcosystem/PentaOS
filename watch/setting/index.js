import { settingText } from '../common/prompts'
import { PC } from '../common/may-tinh'
import { phonePrompts, DEFAULT_VIDEO } from '../common/phone'

AppSettingsPage({
  build(props) {
    const store = props.settingsStorage
    const line = (text, size = '14px', color = '#777777') => Text({ paragraph: true, style: { fontSize: size, color, margin: '6px 0' } }, [text])
    const input = (label, key, placeholder) => TextInput({
      label,
      settingsKey: key,
      placeholder,
      labelStyle: { fontSize: '14px', color: '#777777' },
      subStyle: { fontSize: '18px', color: '#111111', minHeight: '28px' }
    })
    const paired = !!settingText(store.getItem('token'))
    return Section({ style: { padding: '16px' } }, [
      line('Máy tính', '20px', '#111111'),
      line('Đã có sẵn trong app. Chỉ điền khi đổi sang máy tính khác.'),
      input(`Địa chỉ máy tính (có sẵn: ${PC.hosts[0]})`, 'address', PC.hosts[0]),
      input(`Tên đăng nhập (có sẵn: ${PC.user})`, 'user', PC.user),
      line(paired ? '✓ Đã ghép với máy tính' : 'Chưa ghép. Mở app PentaAI trên đồng hồ, chạm ngũ giác rồi bấm Cho phép trên máy tính.'),
      ...(paired ? [Button({ label: 'Bỏ ghép', style: { fontSize: '14px', margin: '6px 0 16px' }, onClick: () => store.removeItem('token') })] : []),
      line('Yêu cầu trên ngũ giác', '20px', '#111111'),
      line('Sửa trên máy tính: PentaKuru → Cài đặt → Đồng hồ & điện thoại. AI Flow cũng bật và đặt ở đó.'),
      line('Khi máy tính tắt', '20px', '#111111'),
      line('Đồng hồ tự chuyển sang điều khiển PentaMusic và PentaClip trên điện thoại này. Muốn đổi tay thì bấm Máy tính / Điện thoại ở đáy màn hình đồng hồ.'),
      ...phonePrompts(settingText(store.getItem('video'))).map((text, i) => line(`${i + 1}. ${text}`, '16px', '#111111')),
      input('Sửa câu 2, ví dụ: Video về lịch sử', 'video', DEFAULT_VIDEO)
    ])
  }
})
