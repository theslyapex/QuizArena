// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/app_theme.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  State<ResetPasswordScreen> createState()=>_ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen>{
  final _password=TextEditingController();
  final _confirm=TextEditingController();
  bool _busy=false,_obscure=true;
  String? _message;
  @override
  void dispose(){_password.dispose();_confirm.dispose();super.dispose();}
  Future<void> _save() async{
    if(_password.text.length<8){setState(()=>_message='رمز عبور باید حداقل ۸ نویسه باشد.');return;}
    if(_password.text!=_confirm.text){setState(()=>_message='تکرار رمز عبور مطابقت ندارد.');return;}
    setState(()=>_busy=true);
    try{
      await Supabase.instance.client.auth.updateUser(UserAttributes(password:_password.text));
      if(!mounted)return;
      setState(()=>_message='رمز عبور با موفقیت تغییر کرد. اکنون می‌توانی با رمز جدید وارد شوی.');
      await Supabase.instance.client.auth.signOut();
    }on AuthException catch(e){
      if(mounted)setState(()=>_message=e.message.toLowerCase().contains('same')?'رمز جدید باید با رمز قبلی متفاوت باشد.':'تغییر رمز انجام نشد. دوباره درخواست بازیابی بده.');
    }catch(_){if(mounted)setState(()=>_message='ارتباط با سرور برقرار نشد.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('تنظیم رمز عبور جدید')),
    body:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:440),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(height:82,width:82,decoration:BoxDecoration(color:AppTheme.primary.withValues(alpha:.16),borderRadius:BorderRadius.circular(24)),child:const Icon(Icons.lock_reset_rounded,size:42,color:AppTheme.accent)),
        const SizedBox(height:24),
        Text('یک رمز تازه انتخاب کن',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w800)),
        const SizedBox(height:8),
        const Text('پس از ذخیره، برای ورود به حساب از رمز جدید استفاده کن.',style:TextStyle(color:AppTheme.textMuted,height:1.8)),
        const SizedBox(height:24),
        TextField(controller:_password,obscureText:_obscure,decoration:InputDecoration(labelText:'رمز عبور جدید',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:IconButton(onPressed:()=>setState(()=>_obscure=!_obscure),icon:Icon(_obscure?Icons.visibility_outlined:Icons.visibility_off_outlined)))),
        const SizedBox(height:14),
        TextField(controller:_confirm,obscureText:_obscure,decoration:const InputDecoration(labelText:'تکرار رمز عبور',prefixIcon:Icon(Icons.lock_reset_rounded))),
        if(_message!=null)...[const SizedBox(height:16),Text(_message!,style:const TextStyle(height:1.7,color:AppTheme.accent))],
        const SizedBox(height:22),
        FilledButton(onPressed:_busy?null:_save,style:FilledButton.styleFrom(minimumSize:const Size.fromHeight(54)),child:_busy?const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)):const Text('ذخیره رمز جدید')),
      ]),
    ))),
  );
}
