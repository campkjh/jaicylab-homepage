using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace JaicyDesk
{
    /// <summary>색 — 맥 프로그램 기본 테마 값 그대로</summary>
    static class C
    {
        public static SolidColorBrush H(uint rgb, double a = 1) { var b = new SolidColorBrush(Hue(rgb, a)); b.Freeze(); return b; }
        public static Color Hue(uint rgb, double a = 1) => Color.FromArgb((byte)Math.Round(a * 255), (byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
        public static readonly Brush Canvas = H(0xF9F9FA), Sheet = H(0xFFFFFF), Line = H(0xF1F1F4), Soft1 = H(0xF6F6F8), Box = H(0xE9E9EE), Fill = H(0xF2F2F5), Press = H(0xE9E9EE), On = H(0xF1F1F3), Hover = H(0x2B2B33, 0.045);
        public static readonly Brush Ink = H(0x2B2B33), Soft = H(0x4E4E58), Muted = H(0x85858F), Faint = H(0x85858F, 0.75), Dark = H(0x33333D);
        public static readonly Brush Brand = H(0x3182F6), BrandInk = H(0x2272EB), BrandSoft = H(0xE8F3FF), Danger = H(0xD92D2D), Red = H(0xE5484D), Sat = H(0x2563EB);
        public static readonly Brush None = Brushes.Transparent, Paper = H(0xF4F4F6), Dim = H(0x000000, 0.2);
        /// <summary>단추 · 입력 칸 바탕 — 색을 채우지 않은 옅은 유리 느낌</summary>
        public static readonly Brush Glass = Fade(0xFFFFFF, 0xFAFAFC), GlassOver = Fade(0xFBFBFC, 0xF3F3F6);
        static Brush Fade(uint a, uint b) { var g = new LinearGradientBrush(Hue(a), Hue(b), 90); g.Freeze(); return g; }
    }

    sealed class Tone
    {
        public readonly Brush Dot, Text, Fill;
        public readonly uint Rgb;
        Tone(uint d, uint t, double a) { Rgb = d; Dot = C.H(d); Text = C.H(t); Fill = C.H(d, a); }
        static readonly Dictionary<string, Tone> All = new Dictionary<string, Tone>
        {
            ["blue"] = new Tone(0x3B82F6, 0x1D4ED8, .15), ["green"] = new Tone(0x10B981, 0x047857, .15), ["red"] = new Tone(0xEF4444, 0xB91C1C, .15), ["amber"] = new Tone(0xF59E0B, 0xA84B06, .17),
            ["purple"] = new Tone(0x8B5CF6, 0x6D28D9, .18), ["sky"] = new Tone(0x0EA5E9, 0x0369A1, .15), ["indigo"] = new Tone(0x6366F1, 0x4338CA, .18), ["pink"] = new Tone(0xF472B6, 0xBE185D, .17),
            ["gray"] = new Tone(0x8B93A1, 0x52525B, .17),
        };
        public static Tone Of(string n) => n != null && All.TryGetValue(n, out var t) ? t : All["gray"];
        public static readonly (string key, string label)[] Choices = { ("blue", "파랑"), ("green", "초록"), ("red", "빨강"), ("amber", "노랑"), ("purple", "보라"), ("gray", "회색") };
    }

    static class Look
    {
        public static readonly FontFamily Font = new FontFamily(new Uri("pack://application:,,,/JaicyLab;component/"), "./Fonts/#Pretendard, Malgun Gothic, Segoe UI Symbol, Segoe UI Emoji");
        public static readonly FontFamily Mono = new FontFamily("Consolas, Malgun Gothic");
        public static readonly FontWeight W4 = FontWeights.Normal, W5 = FontWeights.Medium, W6 = FontWeights.SemiBold, W7 = FontWeights.Bold;

        static readonly Dictionary<string, BitmapSource> Art = new Dictionary<string, BitmapSource>();
        public static BitmapSource Asset(string name)
        {
            if (Art.TryGetValue(name, out var i)) return i;
            var b = new BitmapImage();
            b.BeginInit();
            b.CacheOption = BitmapCacheOption.OnLoad;
            b.UriSource = new Uri("pack://application:,,,/JaicyLab;component/Assets/" + name + ".png");
            b.EndInit();
            b.Freeze();
            return Art[name] = b;
        }

        /// <summary>윈도우 기본 부품(메뉴 · 스크롤 막대 · 도움말)을 우리 모양으로</summary>
        public static ResourceDictionary Styles() => (ResourceDictionary)XamlReader.Parse(@"
<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>
  <Style TargetType='{x:Type ScrollBar}'>
    <Setter Property='Background' Value='Transparent'/><Setter Property='Width' Value='11'/><Setter Property='MinWidth' Value='0'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type ScrollBar}'>
      <Grid Background='Transparent'><Track x:Name='PART_Track' IsDirectionReversed='True'>
        <Track.DecreaseRepeatButton><RepeatButton Command='ScrollBar.PageUpCommand' Focusable='False'><RepeatButton.Template><ControlTemplate><Border Background='Transparent'/></ControlTemplate></RepeatButton.Template></RepeatButton></Track.DecreaseRepeatButton>
        <Track.IncreaseRepeatButton><RepeatButton Command='ScrollBar.PageDownCommand' Focusable='False'><RepeatButton.Template><ControlTemplate><Border Background='Transparent'/></ControlTemplate></RepeatButton.Template></RepeatButton></Track.IncreaseRepeatButton>
        <Track.Thumb><Thumb MinHeight='36'><Thumb.Template><ControlTemplate TargetType='Thumb'><Border x:Name='b' CornerRadius='3' Margin='2,3,3,3' Background='#26000000'/>
          <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#50000000'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
      </Track></Grid></ControlTemplate></Setter.Value></Setter>
    <Style.Triggers><Trigger Property='Orientation' Value='Horizontal'><Setter Property='Width' Value='Auto'/><Setter Property='Height' Value='11'/>
      <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type ScrollBar}'><Grid Background='Transparent'><Track x:Name='PART_Track'>
        <Track.Thumb><Thumb MinWidth='36'><Thumb.Template><ControlTemplate TargetType='Thumb'><Border CornerRadius='3' Margin='3,2,3,3' Background='#26000000'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track></Grid></ControlTemplate></Setter.Value></Setter>
    </Trigger></Style.Triggers>
  </Style>
  <Style TargetType='{x:Type ToolTip}'>
    <Setter Property='HasDropShadow' Value='False'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type ToolTip}'>
      <Border Background='#FF33333D' CornerRadius='8' Padding='9,5'><ContentPresenter TextElement.Foreground='White' TextElement.FontSize='12'/></Border></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType='{x:Type ContextMenu}'>
    <Setter Property='HasDropShadow' Value='False'/><Setter Property='OverridesDefaultStyle' Value='True'/><Setter Property='Grid.IsSharedSizeScope' Value='True'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type ContextMenu}'>
      <Grid><Border Margin='12,6,12,16' CornerRadius='14' Background='White'><Border.Effect><DropShadowEffect BlurRadius='20' ShadowDepth='5' Direction='270' Opacity='0.13' Color='#14183C'/></Border.Effect></Border>
      <Border Margin='12,6,12,16' CornerRadius='14' Background='White' BorderBrush='#E9E9EE' BorderThickness='1' Padding='5'>
        <ScrollViewer MaxHeight='420' VerticalScrollBarVisibility='Auto' CanContentScroll='False'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></Border></Grid></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style x:Key='{x:Static MenuItem.SeparatorStyleKey}' TargetType='{x:Type Separator}'>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type Separator}'><Border Height='1' Margin='8,5' Background='#F1F1F4'/></ControlTemplate></Setter.Value></Setter>
  </Style>
  <Style TargetType='{x:Type MenuItem}'>
    <Setter Property='OverridesDefaultStyle' Value='True'/>
    <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='{x:Type MenuItem}'>
      <Border x:Name='bg' CornerRadius='9' Background='Transparent' Padding='8,0' MinHeight='34' MinWidth='120'>
        <Grid><Grid.ColumnDefinitions><ColumnDefinition Width='20'/><ColumnDefinition Width='*'/><ColumnDefinition Width='Auto'/></Grid.ColumnDefinitions>
          <Path x:Name='check' Data='M1,5 L4.4,8.4 L11,1.4' Stroke='#2B2B33' StrokeThickness='1.7' StrokeStartLineCap='Round' StrokeEndLineCap='Round' StrokeLineJoin='Round' VerticalAlignment='Center' HorizontalAlignment='Left' Visibility='Hidden'/>
          <ContentPresenter Grid.Column='1' ContentSource='Header' VerticalAlignment='Center' Margin='0,0,12,0'/>
          <Path x:Name='arrow' Grid.Column='2' Data='M0,0 L4,4 L0,8' Stroke='#85858F' StrokeThickness='1.5' StrokeStartLineCap='Round' StrokeEndLineCap='Round' VerticalAlignment='Center' Visibility='Collapsed'/>
          <Popup x:Name='PART_Popup' AllowsTransparency='True' Focusable='False' Placement='Right' HorizontalOffset='-6' VerticalOffset='-12' IsOpen='{Binding IsSubmenuOpen, RelativeSource={RelativeSource TemplatedParent}}' PopupAnimation='Fade'>
            <Grid><Border Margin='12,6,12,16' CornerRadius='14' Background='White'><Border.Effect><DropShadowEffect BlurRadius='20' ShadowDepth='5' Direction='270' Opacity='0.13' Color='#14183C'/></Border.Effect></Border>
            <Border Margin='12,6,12,16' CornerRadius='14' Background='White' BorderBrush='#E9E9EE' BorderThickness='1' Padding='5'>
              <ScrollViewer MaxHeight='420' VerticalScrollBarVisibility='Auto' CanContentScroll='False'><ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/></ScrollViewer></Border></Grid></Popup>
        </Grid></Border>
      <ControlTemplate.Triggers>
        <Trigger Property='IsHighlighted' Value='True'><Setter TargetName='bg' Property='Background' Value='#F1F1F3'/></Trigger>
        <Trigger Property='IsChecked' Value='True'><Setter TargetName='check' Property='Visibility' Value='Visible'/></Trigger>
        <Trigger Property='HasItems' Value='True'><Setter TargetName='arrow' Property='Visibility' Value='Visible'/></Trigger>
        <Trigger Property='IsEnabled' Value='False'><Setter TargetName='bg' Property='Opacity' Value='0.4'/></Trigger>
      </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
  </Style>
</ResourceDictionary>");
    }
}
