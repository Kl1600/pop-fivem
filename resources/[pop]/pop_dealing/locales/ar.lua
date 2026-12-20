-- العربية
Locales['ar'] = {
    _rtl = true,
    -- Kit commun (ne pas supprimer)
    cancel             = 'إلغاء',
    confirm            = 'تأكيد',
    close              = 'إغلاق',
    interact           = 'تفاعل',
    progress_cancelled = 'تم إلغاء الإجراء',
    no_permission      = 'ليس لديك صلاحية',
    wrong_job          = 'ليست لديك الوظيفة المطلوبة',
    too_far            = 'أنت بعيد جدًا',
    not_enough_money   = 'لا تملك مالًا كافيًا',
    missing_item       = 'تحتاج إلى: %s',
    inventory_full     = 'حقيبتك ممتلئة',
    cooldown           = 'يرجى الانتظار %s ث',
    busy               = 'أنت مشغول بالفعل',
    error              = 'حدث خطأ ما',

    -- Textes propres au script :
    -- وضع البيع
    selling_stopped      = 'تم إيقاف البيع.',
    selling_no_drug      = 'ليس لديك مخدرات للبيع.',
    selling_started      = 'البيع مفعّل: حدّد الزبائن على الخريطة واذهب إليهم.',
    selling_out_of_stock = 'نفدت المخدرات: تم إيقاف وضع البيع.',
    selling_last_sold    = 'تم بيع آخر كيس: انتهى البيع.',

    -- الصفقة
    customer_busy        = 'هذا الزبون يتحدث مع شخص آخر.',
    not_enough_drug      = 'لا يكفي %s (%d/%d).',
    deal_inventory_full  = 'الحقيبة ممتلئة، تم إلغاء الصفقة.',
    deal_done_title      = 'تمت الصفقة',
    deal_done_message    = 'تم البيع: <b>%d %s</b> مقابل <b>$%d</b>',
    bust_title           = 'فخ!',
    bust_message         = 'هذا الزبون كان شرطيًا متخفيًا...',
    bust_badge           = 'BUST',
    alert_title          = 'بلاغ',
    alert_badge          = 'الشرطة',
    alert_label          = 'صفقة مخدرات مشبوهة (%s)',
    unknown_place        = '?',

    -- الزبون
    prompt_key           = 'اسحب',
    prompt_default       = 'بضاعة',
    blip_default         = 'زبون (صفقة)',

    -- أوامر الإدارة
    admin_ingame_only    = '[pop_dealing] يُستخدم داخل اللعبة',
    admin_spawned        = 'تم إنشاء زبون #%d: %s x%d (السعر المقترح $%d/و، الحد $%d/و)',
    admin_list_line      = '[pop_dealing] #%d zone=%d drug=%s x%d max=$%d/u claimed=%s coords=%.1f,%.1f,%.1f',
    admin_list_empty     = '[pop_dealing] لا يوجد زبون نشط',
    admin_cleared        = 'تم حذف كل الزبائن.',

    -- قائمة العرض (NUI)
    ui_eyebrow           = 'زبون مهتم',
    ui_badge             = 'صفقة',
    ui_quantity          = 'الكمية',
    ui_market            = 'السوق',
    ui_total             = 'المجموع',
    ui_your_offer        = 'عرضك',
    ui_per_unit          = ' / للوحدة',
    ui_market_price      = 'سعر السوق',
    ui_leave             = 'انصرف',
    ui_propose           = 'اعرض',
    ui_drug_default      = 'مخدر',
    ui_thinking          = 'إنه يفكر...',
    ui_accepted          = 'تمت الصفقة.',
    ui_too_high          = 'غالٍ جدًا بالنسبة له.',
    ui_walkaway          = 'لقد رحل.',
}
